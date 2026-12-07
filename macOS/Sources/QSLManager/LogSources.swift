import Foundation
import Network

typealias Record = [String: String]

// MARK: - Stable QSO identity and merging

enum QSOKey {
    /// Identifies a QSO independently of the source: callsign, date, HHMM, band.
    static func key(_ f: Record) -> String {
        let t = String((( f["time_on"] ?? "") + "0000").prefix(4))
        return "q:" + (f["call"] ?? "").uppercased() + "|" + (f["qso_date"] ?? "") + "|" + t + "|" + (f["band"] ?? "").lowercased()
    }

    static func minutes(_ f: Record) -> Int? {
        let t = f["time_on"] ?? ""
        guard t.count >= 4, let h = Int(t.prefix(2)), let m = Int(t.dropFirst(2).prefix(2)) else { return nil }
        return h * 60 + m
    }

    /// Parses a state key, new ("q:CALL|DATE|HHMM|BAND") or old ("CALL|DATE|TIME|BAND|MODE").
    static func parse(_ k: String) -> (group: String, minutes: Int)? {
        var s = k
        if s.hasPrefix("q:") { s.removeFirst(2) }
        let p = s.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard p.count >= 4, p[1].count == 8, p[2].count >= 4,
              let h = Int(p[2].prefix(2)), let m = Int(p[2].dropFirst(2).prefix(2)) else { return nil }
        return (p[0].uppercased() + "|" + p[1] + "|" + p[3].lowercased(), h * 60 + m)
    }

    /// Joins the records of several sources: same call, date and band, time within ±2 minutes.
    static func merge(_ groups: [[Record]]) -> [Record] {
        var out: [Record] = []
        var idx: [String: [Int]] = [:]
        for g in groups {
            for var r in g {
                let call = (r["call"] ?? "").uppercased()
                guard !call.isEmpty, let date = r["qso_date"], !date.isEmpty else { continue }
                r["band"] = (r["band"] ?? "").lowercased()
                let k = call + "|" + date + "|" + (r["band"] ?? "")
                let m1 = minutes(r)
                var found: Int?
                for i in idx[k] ?? [] {
                    if let a = m1, let b = minutes(out[i]), abs(a - b) <= 2 { found = i; break }
                }
                guard let i = found else {
                    idx[k, default: []].append(out.count)
                    out.append(r)
                    continue
                }
                for (kk, v) in r {
                    switch kk {
                    case "app_qslm_src":
                        let cur = out[i][kk] ?? ""
                        if !cur.contains(v) { out[i][kk] = cur.isEmpty ? v : cur + "+" + v }
                    case "lotw_qsl_rcvd", "eqsl_qsl_rcvd":
                        if v.uppercased() == "Y" { out[i][kk] = "Y" }
                    default:
                        if (out[i][kk] ?? "").isEmpty && !v.isEmpty { out[i][kk] = v }
                    }
                }
            }
        }
        return out
    }

    static func tag(_ recs: [Record], _ src: String) -> [Record] {
        recs.map { var r = $0; r["app_qslm_src"] = src; return r }
    }
}

// MARK: - LoTW, eQSL, local file

enum LogDownloads {
    private static func get(_ url: URL, timeout: TimeInterval) async throws -> String {
        var req = URLRequest(url: url)
        req.setValue(QRZService.agent, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = timeout
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode != 200 { throw AppError("HTTP \(h.statusCode)") }
        return String(decoding: data, as: UTF8.self)
    }

    static func htmlText(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return t.isEmpty ? "login?" : String(t.prefix(160))
    }

    static func lotw(user: String, password: String) async throws -> [Record] {
        var c = URLComponents(string: "https://lotw.arrl.org/lotwuser/lotwreport.adi")!
        c.queryItems = [.init(name: "login", value: user), .init(name: "password", value: password),
                        .init(name: "qso_query", value: "1"), .init(name: "qso_qsl", value: "no"),
                        .init(name: "qso_qsorxsince", value: "1900-01-01"), .init(name: "qso_withown", value: "yes")]
        let body = try await get(c.url!, timeout: 300)
        guard body.lowercased().contains("<eoh>") else { throw AppError("LoTW: " + htmlText(body)) }
        let recs = ADIF.parse(body).map { r -> Record in
            var r = r
            // In the LoTW report QSL_RCVD means "confirmed on LoTW".
            if (r["qsl_rcvd"] ?? "").uppercased() == "Y" { r["lotw_qsl_rcvd"] = "Y" }
            r["qsl_rcvd"] = nil; r["qslrdate"] = nil; r["qsl_sent"] = nil
            return r
        }
        return QSOKey.tag(recs, "lotw")
    }

    static func eqsl(user: String, password: String, nick: String) async throws -> [Record] {
        var c = URLComponents(string: "https://www.eqsl.cc/qslcard/DownloadInBox.cfm")!
        c.queryItems = [.init(name: "UserName", value: user), .init(name: "Password", value: password),
                        .init(name: "RcvdSince", value: "190001010000")]
        if !nick.isEmpty { c.queryItems?.append(.init(name: "QTHNickname", value: nick)) }
        let page = try await get(c.url!, timeout: 180)
        guard let r = page.range(of: "downloadedfiles/[^\"'<>\\s]+\\.adi", options: [.regularExpression, .caseInsensitive]) else {
            let lp = page.lowercased()
            if lp.contains("no log entries") || lp.contains("no qsos") { return [] }
            throw AppError("eQSL: " + htmlText(page))
        }
        let body = try await get(URL(string: "https://www.eqsl.cc/" + String(page[r]))!, timeout: 180)
        let recs = ADIF.parse(body).map { r -> Record in
            var r = r
            // Inbox records come from the other station: their RST_SENT is the report we received.
            if let s = r["rst_sent"], !s.isEmpty { r["rst_rcvd"] = s }
            for k in ["rst_sent", "qsl_sent", "qsl_sent_via", "qsl_rcvd", "qslmsg"] { r[k] = nil }
            r["eqsl_qsl_rcvd"] = "Y"
            return r
        }
        return QSOKey.tag(recs, "eqsl")
    }

    static func mldx(_ path: String) throws -> [Record] { try MacLoggerDX.read(path) }

    static func file(_ path: String) throws -> [Record] {
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        return QSOKey.tag(ADIF.parse(String(decoding: data, as: UTF8.self)), "file")
    }
}

// MARK: - UDP (WSJT-X / JTDX "Logged ADIF", N1MM XML, plain ADIF)

enum UDPParser {
    private static func qString(_ b: [UInt8], _ off: inout Int) -> String? {
        guard off + 4 <= b.count else { return nil }
        let n = UInt32(b[off]) << 24 | UInt32(b[off + 1]) << 16 | UInt32(b[off + 2]) << 8 | UInt32(b[off + 3])
        off += 4
        if n == 0xFFFF_FFFF { return "" }
        guard off + Int(n) <= b.count else { return nil }
        defer { off += Int(n) }
        return String(decoding: b[off..<(off + Int(n))], as: UTF8.self)
    }

    static func parse(_ data: Data) -> [Record] {
        let b = [UInt8](data)
        if b.count >= 12, b[0] == 0xAD, b[1] == 0xBC, b[2] == 0xCB, b[3] == 0xDA {
            let type = UInt32(b[8]) << 24 | UInt32(b[9]) << 16 | UInt32(b[10]) << 8 | UInt32(b[11])
            guard type == 12 else { return [] }   // Logged ADIF
            var off = 12
            guard qString(b, &off) != nil, let adif = qString(b, &off) else { return [] }
            return ADIF.parse(adif)
        }
        let s = String(decoding: data, as: UTF8.self)
        let ls = s.lowercased()
        if ls.contains("<contactinfo") { return n1mm(data).map { [$0] } ?? [] }
        if ls.contains("<eor>") || ls.contains("<call:") { return ADIF.parse(s) }
        return []
    }

    static func n1mm(_ data: Data) -> Record? {
        let x = FlatXML.parse(data)
        guard let call = x["call"], !call.isEmpty, let ts = x["timestamp"] else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard let d = f.date(from: ts.trimmingCharacters(in: .whitespaces)) else { return nil }
        f.dateFormat = "yyyyMMdd"; let date = f.string(from: d)
        f.dateFormat = "HHmmss"; let time = f.string(from: d)
        var r: Record = ["call": call.uppercased(), "qso_date": date, "time_on": time, "mode": (x["mode"] ?? "").uppercased(),
                         "rst_sent": x["snt"] ?? "", "rst_rcvd": x["rcv"] ?? "", "name": x["name"] ?? ""]
        if let fs = x["txfreq"] ?? x["rxfreq"], let v = Double(fs), v > 0 {
            let mhz = v / 100_000   // N1MM frequencies are in 10 Hz units
            r["freq"] = String(format: "%.5f", mhz)
            r["band"] = band(for: mhz)
        } else if let bs = x["band"], let v = Double(bs) {
            r["band"] = band(for: v)
        }
        return r
    }

    static func band(for mhz: Double) -> String {
        let bands: [(Double, Double, String)] = [(1.8, 2.0, "160m"), (3.5, 4.0, "80m"), (5.0, 5.5, "60m"), (7.0, 7.3, "40m"),
            (10.1, 10.15, "30m"), (14.0, 14.35, "20m"), (18.068, 18.168, "17m"), (21.0, 21.45, "15m"),
            (24.89, 24.99, "12m"), (28.0, 29.7, "10m"), (50, 54, "6m"), (70, 71, "4m"), (144, 148, "2m"), (430, 440, "70cm")]
        return bands.first { mhz >= $0.0 && mhz <= $0.1 }?.2 ?? ""
    }
}

/// Listens for logged QSOs on a UDP port.
final class UDPReceiver {
    private var listener: NWListener?
    private(set) var port: UInt16 = 0
    private let onRecords: ([Record]) -> Void
    private let onError: (String) -> Void

    init(onRecords: @escaping ([Record]) -> Void, onError: @escaping (String) -> Void) {
        self.onRecords = onRecords
        self.onError = onError
    }

    func start(port: UInt16) {
        stop()
        guard let p = NWEndpoint.Port(rawValue: port) else { return }
        do {
            let params = NWParameters.udp
            params.allowLocalEndpointReuse = true
            let l = try NWListener(using: params, on: p)
            l.newConnectionHandler = { [weak self] conn in
                conn.start(queue: .global())
                self?.receive(conn)
            }
            l.stateUpdateHandler = { [weak self] st in
                if case .failed(let e) = st { self?.onError("UDP \(port): \(e.localizedDescription)") }
            }
            l.start(queue: .global())
            listener = l
            self.port = port
        } catch {
            onError("UDP \(port): \(error.localizedDescription)")
        }
    }

    private func receive(_ conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            if let data, !data.isEmpty {
                let recs = UDPParser.parse(data)
                if !recs.isEmpty { self?.onRecords(recs) }
            }
            if error == nil { self?.receive(conn) }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        port = 0
    }
}
