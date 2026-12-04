import Foundation

/// Access to the QRZ.com Logbook API (logbook.qrz.com/api) and XML callsign lookup.
final class QRZService {
    static let agent = "QSLManager/1.0 (IU6CWS)"
    private let logbookURL = URL(string: "https://logbook.qrz.com/api")!
    private var xmlSessionKey: String?

    // MARK: - Logbook

    private func formEncode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    private func post(_ params: [(String, String)]) async throws -> [String: String] {
        var req = URLRequest(url: logbookURL)
        req.httpMethod = "POST"
        req.setValue(Self.agent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 60
        req.httpBody = params.map { "\($0.0)=\(formEncode($0.1))" }.joined(separator: "&").data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw AppError("QRZ HTTP \(http.statusCode)")
        }
        return Self.parseResponse(String(decoding: data, as: UTF8.self))
    }

    static func htmlDecode(_ s: String) -> String {
        s.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    static func urlDecode(_ s: String) -> String {
        let plus = s.replacingOccurrences(of: "+", with: " ")
        return plus.removingPercentEncoding ?? plus
    }

    /// The response is "KEY=value&KEY=value&ADIF=<adif>". The ADIF part may contain HTML entities.
    static func parseResponse(_ body: String) -> [String: String] {
        var result: [String: String] = [:]
        var head = body
        if let r = body.range(of: "ADIF=") {
            head = String(body[..<r.lowerBound])
            var adif = String(body[r.upperBound...])
            // Cut at a following "&KEY=" parameter, if any.
            if let next = adif.range(of: "&[A-Z_]+=", options: .regularExpression) {
                head += "&" + String(adif[adif.index(after: next.lowerBound)...])
                adif = String(adif[..<next.lowerBound])
            }
            result["ADIF"] = htmlDecode(adif.contains("%3C") || adif.contains("%3c") ? urlDecode(adif) : adif)
        }
        for pair in head.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2 else { continue }
            result[kv[0].uppercased()] = urlDecode(kv[1])
        }
        return result
    }

    /// Number of QSOs QRZ.com reports for the logbook (ACTION=STATUS), if available.
    func bookCount(apiKey: String) async -> Int? {
        guard let r = try? await post([("KEY", apiKey), ("ACTION", "STATUS")]), r["RESULT"] == "OK" else { return nil }
        if let data = r["DATA"] {
            let decoded = Self.urlDecode(data)
            for pair in decoded.split(whereSeparator: { $0 == "&" || $0 == "\n" }) {
                let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
                if kv.count == 2, kv[0].uppercased() == "COUNT", let n = Int(kv[1].trimmingCharacters(in: .whitespaces)) { return n }
            }
        }
        return r["COUNT"].flatMap { Int($0) }
    }

    func status(apiKey: String) async throws -> String {
        let r = try await post([("KEY", apiKey), ("ACTION", "STATUS")])
        guard r["RESULT"] == "OK" else { throw AppError(r["REASON"] ?? "QRZ: \(r["RESULT"] ?? "?")") }
        return r["DATA"] ?? "OK"
    }

    /// Downloads the whole logbook, page by page (AFTERLOGID), until no new records arrive.
    func fetchLogbook(apiKey: String, progress: @escaping (Int) -> Void) async throws -> [[String: String]] {
        var all: [[String: String]] = []
        var seen = Set<String>()
        var after = 0
        let pageSize = 250
        for _ in 0..<1000 {
            var r: [String: String] = [:]
            var lastError: Error?
            for attempt in 0..<3 {
                do { r = try await post([("KEY", apiKey), ("ACTION", "FETCH"),
                                         ("OPTION", "MAX:\(pageSize),AFTERLOGID:\(after)")]); lastError = nil; break }
                catch { lastError = error; try? await Task.sleep(nanoseconds: UInt64(attempt + 1) * 2_000_000_000) }
            }
            if let e = lastError { throw AppError("QRZ (\(all.count) QSO): \(e.localizedDescription)") }

            if r["RESULT"] != "OK" {
                let reason = (r["REASON"] ?? "").lowercased()
                if r["COUNT"] == "0" || reason.contains("no log") || reason.contains("not found") || reason.contains("no record") { break }
                throw AppError(r["REASON"] ?? "QRZ: \(r["RESULT"] ?? "?")")
            }
            let recs = ADIF.parse(r["ADIF"] ?? "")
            if recs.isEmpty { break }
            var maxId = after
            var added = 0
            for rec in recs {
                let key = rec["app_qrzlog_logid"] ?? ADIF.record(rec)
                if seen.insert(key).inserted { all.append(rec); added += 1 }
                if let id = Int(rec["app_qrzlog_logid"] ?? "") { maxId = max(maxId, id) }
            }
            progress(all.count)
            // Stop only when the page brought nothing new or the log id did not move forward.
            if added == 0 || maxId < after { break }
            after = maxId + 1
        }
        return all
    }

    /// Re-uploads a QSO with QSL_SENT = Y (REPLACE).
    func markSent(apiKey: String, fields: [String: String], via: String) async throws {
        var f = fields.filter { !$0.key.hasPrefix("app_qrzlog") }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "UTC")
        df.dateFormat = "yyyyMMdd"
        f["qsl_sent"] = "Y"
        f["qsl_sdate"] = df.string(from: Date())
        f["qsl_sent_via"] = via
        let r = try await post([("KEY", apiKey), ("ACTION", "INSERT"), ("OPTION", "REPLACE"),
                                ("ADIF", ADIF.record(f))])
        guard r["RESULT"] == "OK" || r["RESULT"] == "REPLACE" else {
            throw AppError(r["REASON"] ?? "QRZ: \(r["RESULT"] ?? "?")")
        }
    }

    // MARK: - XML lookup

    private func xmlGet(_ query: String) async throws -> [String: String] {
        guard let url = URL(string: "https://xmldata.qrz.com/xml/current/?" + query) else { throw AppError("URL") }
        var req = URLRequest(url: url)
        req.setValue(Self.agent, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 30
        let (data, _) = try await URLSession.shared.data(for: req)
        return FlatXML.parse(data)
    }

    private func login(user: String, password: String) async throws -> String {
        let q = "username=\(formEncode(user));password=\(formEncode(password));agent=QSLManager1.0"
        let r = try await xmlGet(q)
        guard let key = r["key"], !key.isEmpty else { throw AppError(r["error"] ?? "QRZ login failed") }
        xmlSessionKey = key
        return key
    }

    func lookup(call: String, user: String, password: String) async throws -> ContactInfo {
        for attempt in 0..<2 {
            let key: String
            if let k = xmlSessionKey, attempt == 0 { key = k } else { key = try await login(user: user, password: password) }
            let r = try await xmlGet("s=\(key);callsign=\(formEncode(call))")
            if let err = r["error"] {
                let e = err.lowercased()
                if e.contains("not found") { return ContactInfo(email: nil, name: nil, lookedUp: Date()) }
                if e.contains("session") || e.contains("invalid") || e.contains("timeout") { xmlSessionKey = nil; continue }
                if r["call"] == nil { throw AppError(err) }
            }
            let first = r["fname"] ?? ""
            let last = r["name"] ?? ""
            let full = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
            let email = r["email"].flatMap { $0.contains("@") ? $0 : nil }
            return ContactInfo(email: email, name: full.isEmpty ? nil : full, lookedUp: Date())
        }
        throw AppError("QRZ session error")
    }
}

/// Flattens a simple XML document into element-name → text (first occurrence).
final class FlatXML: NSObject, XMLParserDelegate {
    private(set) var values: [String: String] = [:]
    private var text = ""

    static func parse(_ data: Data) -> [String: String] {
        let p = XMLParser(data: data)
        let d = FlatXML()
        p.delegate = d
        p.parse()
        return d.values
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let k = elementName.lowercased()
        if !t.isEmpty && values[k] == nil { values[k] = t }
        text = ""
    }
}
