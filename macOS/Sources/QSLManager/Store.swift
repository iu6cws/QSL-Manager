import SwiftUI
import AppKit
import UniformTypeIdentifiers

private struct Persisted: Codable {
    var qsos: [QSO]?                    // version 1.0.x
    var src: [String: [Record]]?        // last records of each source + UDP QSOs
    var states: [String: QSLState]
    var contacts: [String: ContactInfo]
    var log: [LogEntry]
    var lastSync: Date?
}

@MainActor
final class Store: ObservableObject {
    @Published var qsos: [QSO] = []
    @Published var states: [String: QSLState] = [:]
    @Published var contacts: [String: ContactInfo] = [:]
    @Published var log: [LogEntry] = []
    @Published var lastSync: Date?
    @Published var busy = false
    @Published var progressText = ""
    @Published var nextAutoRun: Date?

    let settings = AppSettings.shared
    private let qrz = QRZService()
    /// Last records downloaded from each source, and the QSOs received by UDP.
    private var srcMLDX: [Record] = []
    private var mldxPrint = ""
    private var mldxTask: Task<Void, Never>?
    private var srcQRZ: [Record] = [], srcLoTW: [Record] = [], srcEQSL: [Record] = [], srcFile: [Record] = [], udp: [Record] = []
    private var autoTask: Task<Void, Never>?

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("QSLManager", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("data.json")
    }

    init() { load() }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let p = try? JSONDecoder().decode(Persisted.self, from: data) else { return }
        states = p.states; contacts = p.contacts; log = p.log; lastSync = p.lastSync
        if let src = p.src {
            srcQRZ = src["qrz"] ?? []; srcMLDX = src["mldx"] ?? []; srcLoTW = src["lotw"] ?? []; srcEQSL = src["eqsl"] ?? []
            srcFile = src["file"] ?? []; udp = src["udp"] ?? []
        } else {
            srcQRZ = (p.qsos ?? []).map { $0.fields }   // version 1.0.x: everything came from QRZ
        }
        rebuild()
    }

    func save() {
        let p = Persisted(qsos: nil, src: ["qrz": srcQRZ, "mldx": srcMLDX, "lotw": srcLoTW, "eqsl": srcEQSL, "file": srcFile, "udp": udp],
                          states: states, contacts: contacts, log: Array(log.suffix(1000)), lastSync: lastSync)
        if let data = try? JSONEncoder().encode(p) { try? data.write(to: fileURL, options: .atomic) }
    }

    func addLog(_ text: String, error: Bool = false) {
        log.append(LogEntry(text: text, isError: error))
        if log.count > 1000 { log.removeFirst(log.count - 1000) }
    }

    // MARK: - Status

    func status(_ q: QSO) -> QSLStatus {
        if let s = states[q.id] {
            if s.ignored { return .ignored }
            if let d = s.sentDate {
                switch s.method ?? .manual {
                case .email: return .sentEmail(d)
                case .print: return .sentPrint(d)
                case .manual: return .sentManual(d)
                }
            }
            return .pending   // explicit choice of the user ("mark as to send")
        }
        if settings.honorQRZSent && q.qrzMarkedSent { return .sentQRZ }
        return .pending
    }

    func email(for q: QSO) -> String? {
        if let e = contacts[q.baseCall]?.email, !e.isEmpty { return e }
        if !q.adifEmail.isEmpty, q.adifEmail.contains("@") { return q.adifEmail }
        return nil
    }

    func displayName(for q: QSO) -> String {
        if !q.name.isEmpty { return q.name }
        return contacts[q.baseCall]?.name ?? ""
    }

    func matches(_ q: QSO, _ f: Filter) -> Bool {
        let s = status(q)
        switch f {
        case .all: return true
        case .pending: return s.isPending
        case .noEmail: return s.isPending && email(for: q) == nil && contacts[q.baseCall]?.lookedUp != nil
        case .sentEmail: if case .sentEmail = s { return true } else { return false }
        case .sentPrint:
            if case .sentPrint = s { return true }
            if case .sentManual = s { return true }
            return false
        case .sentQRZ: if case .sentQRZ = s { return true } else { return false }
        case .ignored: if case .ignored = s { return true } else { return false }
        }
    }

    func list(_ f: Filter, search: String) -> [QSO] {
        let s = search.trimmingCharacters(in: .whitespaces).uppercased()
        return qsos.filter { matches($0, f) && (s.isEmpty || $0.call.contains(s)) }
    }

    func count(_ f: Filter) -> Int { qsos.reduce(0) { $0 + (matches($1, f) ? 1 : 0) } }

    /// Groups QSOs by station, max 4 QSOs per card.
    func cardGroups(_ list: [QSO]) -> [[QSO]] {
        let byCall = Dictionary(grouping: list, by: { $0.call })
        var out: [[QSO]] = []
        for call in byCall.keys.sorted() {
            let s = byCall[call]!.sorted { $0.sortKey < $1.sortKey }
            for start in stride(from: 0, to: s.count, by: 4) {
                out.append(Array(s[start..<min(start + 4, s.count)]))
            }
        }
        return out
    }

    // MARK: - Log sources sync

    func sync() async {
        let s = settings
        guard s.srcQRZ || s.srcMLDX || s.srcLoTW || s.srcEQSL || s.srcFile || s.srcUDP else {
            addLog(L("log.noSource"), error: true); return
        }
        busy = true; defer { busy = false; progressText = "" }
        var parts: [String] = []
        var expected: Int?

        // QRZ.com
        if s.srcQRZ {
            if s.qrzApiKey.isEmpty {
                addLog(L("log.noApiKey"), error: true)
            } else {
                progressText = "QRZ…"
                do {
                    let qrz = self.qrz
                    let key = s.qrzApiKey
                    // Unstructured task: a restart of the automatic cycle must not cancel the download.
                    let recs = try await Task {
                        try await qrz.fetchLogbook(apiKey: key) { n in
                            Task { @MainActor in self.progressText = "QRZ: \(n) QSO…" }
                        }
                    }.value
                    srcQRZ = QSOKey.tag(recs, "qrz")
                    expected = await Task { await qrz.bookCount(apiKey: key) }.value
                } catch {
                    addLog(String(format: L("log.error"), error.localizedDescription), error: true)
                }
            }
            parts.append("QRZ \(srcQRZ.count)")
        } else { srcQRZ = [] }

        // MacLoggerDX
        if s.srcMLDX {
            do {
                srcMLDX = try LogDownloads.mldx(s.mldxPath)
                mldxPrint = MacLoggerDX.fingerprint(s.mldxPath)
            } catch { addLog(String(format: L("log.error"), error.localizedDescription), error: true) }
            parts.append("MacLoggerDX \(srcMLDX.count)")
        } else { srcMLDX = [] }

        // LoTW
        if s.srcLoTW {
            if !s.lotwUser.isEmpty && !s.lotwPassword.isEmpty {
                progressText = "LoTW…"
                do {
                    let (u, p) = (s.lotwUser, s.lotwPassword)
                    srcLoTW = try await Task { try await LogDownloads.lotw(user: u, password: p) }.value
                } catch { addLog(String(format: L("log.error"), error.localizedDescription), error: true) }
            }
            parts.append("LoTW \(srcLoTW.count)")
        } else { srcLoTW = [] }

        // eQSL
        if s.srcEQSL {
            if !s.eqslUser.isEmpty && !s.eqslPassword.isEmpty {
                progressText = "eQSL…"
                do {
                    let (u, p, n) = (s.eqslUser, s.eqslPassword, s.eqslNick)
                    srcEQSL = try await Task { try await LogDownloads.eqsl(user: u, password: p, nick: n) }.value
                } catch { addLog(String(format: L("log.error"), error.localizedDescription), error: true) }
            }
            parts.append("eQSL \(srcEQSL.count)")
        } else { srcEQSL = [] }

        // Local ADIF file
        if s.srcFile {
            let path = s.filePath.trimmingCharacters(in: .whitespaces)
            if !path.isEmpty {
                do { srcFile = try LogDownloads.file(path) }
                catch { addLog(String(format: L("log.fileMissing"), path), error: true) }
            }
            parts.append("ADIF \(srcFile.count)")
        } else { srcFile = [] }

        if s.srcUDP || !udp.isEmpty { parts.append("UDP \(udp.count)") }

        rebuild()
        lastSync = Date()
        addLog(String(format: L("log.syncedAll"), qsos.count, parts.joined(separator: " · ")))
        if let expected, expected != srcQRZ.count {
            addLog(String(format: L("log.countMismatch"), expected, srcQRZ.count), error: true)
        }
        save()
    }

    /// Recomputes the QSO list from the last downloaded sources plus the UDP QSOs.
    func rebuild() {
        let merged = QSOKey.merge([srcQRZ, srcMLDX, srcFile, udp, srcLoTW, srcEQSL])
        qsos = merged.map { QSO(fields: $0) }.sorted { $0.sortKey > $1.sortKey }
        adoptStates()
    }

    /// Keeps the QSL state of a QSO when its identity changes (other source, time rounded
    /// differently, keys of version 1.0.x).
    private func adoptStates() {
        var idx: [String: [(String, Int)]] = [:]
        for k in states.keys {
            if let p = QSOKey.parse(k) { idx[p.group, default: []].append((k, p.minutes)) }
        }
        for q in qsos where states[q.id] == nil {
            if let l = q.fields["app_qrzlog_logid"], let st = states["qrz-" + l] { states[q.id] = st; continue }
            guard let m = QSOKey.minutes(q.fields) else { continue }
            for (k, mm) in idx[q.call + "|" + q.qsoDate + "|" + q.band] ?? [] where abs(mm - m) <= 2 {
                states[q.id] = states[k]
                break
            }
        }
    }

    // MARK: - MacLoggerDX watcher

    /// Checks the MacLoggerDX log every 5 seconds and imports new QSOs.
    func restartMLDXWatch() {
        mldxTask?.cancel()
        mldxTask = nil
        guard settings.srcMLDX else { return }
        mldxTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard let self, !Task.isCancelled else { return }
                await self.checkMLDX()
            }
        }
    }

    private func checkMLDX() async {
        let path = settings.mldxPath
        let fp = MacLoggerDX.fingerprint(path)
        guard !fp.isEmpty, fp != mldxPrint, !busy else { return }
        mldxPrint = fp
        guard let recs = try? LogDownloads.mldx(path) else { return }
        let before = Set(srcMLDX.map { QSOKey.key($0) })
        let newOnes = recs.filter { !before.contains(QSOKey.key($0)) }.count
        srcMLDX = recs
        rebuild()
        save()
        if newOnes > 0 && !before.isEmpty {
            addLog(String(format: L("log.mldxNew"), newOnes))
            if settings.autoMode { await runAutoCycle() }
        }
    }

    // MARK: - UDP

    private lazy var udpReceiver = UDPReceiver(
        onRecords: { [weak self] recs in Task { @MainActor in self?.addUDP(recs) } },
        onError: { [weak self] msg in Task { @MainActor in self?.addLog(String(format: L("log.error"), msg), error: true) } })

    /// Starts, restarts or stops the UDP listener according to the settings.
    func restartUDP() {
        if settings.srcUDP, let p = UInt16(exactly: settings.udpPort), p > 0 {
            if udpReceiver.port != p {
                udpReceiver.start(port: p)
                addLog(String(format: L("log.udpListen"), Int(p)))
            }
        } else if udpReceiver.port != 0 {
            udpReceiver.stop()
        }
    }

    func addUDP(_ recs: [Record]) {
        var have = Set(udp.map { QSOKey.key($0) })
        var added: [Record] = []
        for var r in recs {
            r["app_qslm_src"] = "udp"
            r["band"] = (r["band"] ?? "").lowercased()
            if (r["band"] ?? "").isEmpty, let f = Double(r["freq"] ?? "") { r["band"] = UDPParser.band(for: f) }
            guard !(r["call"] ?? "").isEmpty, !(r["qso_date"] ?? "").isEmpty else { continue }
            let k = QSOKey.key(r)
            guard !have.contains(k) else { continue }
            have.insert(k)
            udp.append(r)
            added.append(r)
        }
        guard !added.isEmpty else { return }
        for r in added {
            addLog(String(format: L("log.udpQSO"), (r["call"] ?? "").uppercased(), r["band"] ?? "", (r["mode"] ?? "").uppercased()))
        }
        rebuild()
        save()
        if settings.autoMode {
            Task { await self.runAutoCycle() }
        }
    }

    func testQRZ() async {
        do {
            _ = try await qrz.status(apiKey: settings.qrzApiKey)
            addLog(L("log.qrzOK"))
        } catch {
            addLog(String(format: L("log.error"), error.localizedDescription), error: true)
        }
    }

    // MARK: - E-mail lookup

    /// Looks up e-mail addresses on QRZ XML for the given QSOs (stations not yet looked up, or forced).
    func lookupEmails(_ list: [QSO], force: Bool = false) async {
        guard !settings.qrzUser.isEmpty, !settings.qrzPassword.isEmpty else {
            addLog(L("log.noXml"), error: true); return
        }
        let calls = Array(Set(list.filter { email(for: $0) == nil }.map { $0.baseCall })).sorted()
        busy = true; defer { busy = false; progressText = "" }
        for (i, call) in calls.enumerated() {
            if !force, let c = contacts[call], let d = c.lookedUp, Date().timeIntervalSince(d) < 7 * 86400 { continue }
            progressText = "\(L("act.lookup")) \(i + 1)/\(calls.count): \(call)"
            do {
                let info = try await qrz.lookup(call: call, user: settings.qrzUser, password: settings.qrzPassword)
                contacts[call] = info
                if info.email != nil { addLog(String(format: L("log.emailFound"), call)) }
                else { addLog(String(format: L("log.noEmail"), call)) }
            } catch {
                addLog(String(format: L("log.error"), "\(call): \(error.localizedDescription)"), error: true)
                if (error as? AppError) != nil { break }
            }
        }
        if !calls.isEmpty { addLog(L("log.lookupDone")) }
        save()
    }

    // MARK: - Sending

    /// Footer added to every e-mail, after the user's text.
    static let signature = """


    --
    This QSL was created and sent automatically with QSL Manager by IU6CWS.
    Free download for macOS and Windows: https://github.com/iu6cws/QSL-Manager
    """

    private static func rstText(_ q: QSO) -> String {
        var parts: [String] = []
        if !q.rstRcvd.isEmpty { parts.append("R " + q.rstRcvd) }
        if !q.rstSent.isEmpty { parts.append("S " + q.rstSent) }
        return parts.isEmpty ? "" : "RST " + parts.joined(separator: "  ")
    }

    private func fill(_ template: String, qsos: [QSO]) -> String {
        guard let first = qsos.first else { return template }
        var name = displayName(for: first).split(separator: " ").first.map(String.init) ?? ""
        if name.isEmpty { name = "OM" }
        let lines = qsos.sorted { $0.sortKey < $1.sortKey }.map {
            "  \($0.cardDate)  \($0.displayTime) UTC  \($0.band)  \($0.freqMHz.isEmpty ? "" : $0.freqMHz + " MHz  ")\($0.mode)  \(Self.rstText($0))"
        }.joined(separator: "\n")
        return template
            .replacingOccurrences(of: "{CALL}", with: first.call)
            .replacingOccurrences(of: "{NAME}", with: name.capitalized)
            .replacingOccurrences(of: "{MYCALL}", with: settings.myCall)
            .replacingOccurrences(of: "{OPNAME}", with: settings.opName)
            .replacingOccurrences(of: "{QSOS}", with: lines)
    }

    private func attachments(for qsos: [QSO]) -> [Attachment] {
        let design = CardDesign.from(settings)
        let groups = cardGroups(qsos)
        var front: [Attachment] = []
        if let jpg = CardRenderer.frontJPEG(design: design) {
            front.append(Attachment(filename: "QSL_\(settings.myCall)_front.jpg", data: jpg, mime: "image/jpeg"))
        }
        return front + groups.enumerated().compactMap { (i, g) -> Attachment? in
            guard let first = g.first,
                  let jpg = CardRenderer.jpeg(design: design, qsos: g, toName: displayName(for: first)) else { return nil }
            let safe = first.call.replacingOccurrences(of: "/", with: "-")
            let suffix = groups.count > 1 ? "_\(i + 1)" : ""
            return Attachment(filename: "QSL_\(settings.myCall)_\(safe)\(suffix).jpg", data: jpg, mime: "image/jpeg")
        }
    }

    private var smtpConfig: Mailer.SMTPConfig {
        let host = settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines)
        var pass = settings.smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        // Google app passwords are shown as "abcd efgh ijkl mnop": the spaces are not part of it.
        if host.lowercased().contains("gmail") || host.lowercased().contains("google") {
            pass = pass.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "")
        }
        return Mailer.SMTPConfig(host: host, port: settings.smtpPort, security: settings.smtpSecurity,
                                 user: settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines), password: pass,
                                 from: settings.fromEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                                 fromName: settings.fromName)
    }

    /// Sends one e-mail per station with its QSL card(s).
    func sendEmails(_ list: [QSO], automatic: Bool = false) async {
        let useSMTP = automatic || settings.emailMethod == "smtp"
        if useSMTP && !settings.smtpConfigured { addLog(L("log.autoNeedsSMTP"), error: true); return }

        let missing = list.filter { email(for: $0) == nil }
        if !missing.isEmpty && !settings.qrzUser.isEmpty && !settings.qrzPassword.isEmpty {
            await lookupEmails(missing)
        }

        busy = true; defer { busy = false; progressText = "" }
        let byCall = Dictionary(grouping: list, by: { $0.call })
        var sent = 0
        for call in byCall.keys.sorted() {
            if automatic && sent >= settings.autoMax { break }
            let qs = byCall[call]!
            guard let to = email(for: qs[0]) else {
                if !automatic { addLog(String(format: L("log.noEmail"), call), error: true) }
                continue
            }
            progressText = "\(L("act.sendEmail")): \(call)"
            let att = attachments(for: qs)
            let subject = fill(settings.emailSubject, qsos: qs)
            let body = fill(settings.emailBody, qsos: qs) + Self.signature
            do {
                if useSMTP {
                    try await Mailer.sendSMTP(smtpConfig, to: to, subject: subject, body: body, attachments: att)
                    addLog(String(format: L("log.sent"), call, to))
                } else {
                    try Mailer.compose(to: to, subject: subject, body: body, attachments: att)
                    addLog(String(format: L("log.composed"), call))
                }
                mark(qs, method: .email, saveNow: false)
                sent += 1
                if settings.writeBackQRZ { await writeBack(qs, via: "E") }
            } catch {
                addLog(String(format: L("log.error"), "\(call): \(error.localizedDescription)"), error: true)
            }
        }
        save()
    }

    func sendTestEmail() async {
        guard settings.smtpConfigured else { addLog(L("log.autoNeedsSMTP"), error: true); return }
        var f: [String: String] = ["call": "IZ0TEST", "qso_date": "20261204", "time_on": "1830",
                                   "band": "20m", "freq": "14.200", "mode": "SSB", "rst_sent": "59", "name": "Test"]
        f["app_qrzlog_logid"] = "0"
        let sample = QSO(fields: f)
        let att = attachments(for: [sample])
        do {
            try await Mailer.sendSMTP(smtpConfig, to: settings.fromEmail, subject: fill(settings.emailSubject, qsos: [sample]),
                                      body: fill(settings.emailBody, qsos: [sample]) + Self.signature, attachments: att)
            addLog(String(format: L("log.testSent"), settings.fromEmail))
        } catch {
            addLog(String(format: L("log.error"), error.localizedDescription), error: true)
        }
        save()
    }

    private func writeBack(_ qs: [QSO], via: String) async {
        for q in qs where !(q.fields["app_qrzlog_logid"] ?? "").isEmpty {   // only QRZ logbook records
            do {
                let qrz = self.qrz, key = settings.qrzApiKey, fields = q.fields
                // Unstructured task: not cancelled if the automatic cycle restarts.
                try await Task { try await qrz.markSent(apiKey: key, fields: fields, via: via) }.value
                addLog(String(format: L("log.writeBack"), q.call))
            } catch {
                addLog(String(format: L("log.error"), "QRZ \(q.call): \(error.localizedDescription)"), error: true)
            }
        }
    }

    // MARK: - Printing / export

    private func pdfData(_ list: [QSO], layout: CardRenderer.Layout) -> Data {
        let cards = cardGroups(list).map { (qsos: $0, name: displayName(for: $0[0])) }
        return CardRenderer.pdf(design: CardDesign.from(settings), cards: cards, layout: layout)
    }

    func printCards(_ list: [QSO], layout: CardRenderer.Layout) {
        guard !list.isEmpty else { return }
        let data = pdfData(list, layout: layout)
        if CardRenderer.printPDF(data, title: "QSL \(settings.myCall)") {
            mark(list, method: .print)
            addLog(String(format: L("log.printed"), cardGroups(list).count))
            if settings.writeBackQRZ { Task { await writeBack(list, via: "B") } }
        }
    }

    func savePDF(_ list: [QSO], layout: CardRenderer.Layout) {
        guard !list.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "QSL_\(settings.myCall)_\(Self.stamp()).pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try pdfData(list, layout: layout).write(to: url) }
        catch { addLog(String(format: L("log.error"), error.localizedDescription), error: true) }
    }

    func saveImages(_ list: [QSO]) {
        guard !list.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = L("act.saveJPG")
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        let byCall = Dictionary(grouping: list, by: { $0.call })
        for (_, qs) in byCall {
            for a in attachments(for: qs) { try? a.data.write(to: dir.appendingPathComponent(a.filename)) }
        }
        NSWorkspace.shared.open(dir)
    }

    private static func stamp() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmm"; return f.string(from: Date())
    }

    // MARK: - Manual marking

    func mark(_ list: [QSO], method: SendMethod?, saveNow: Bool = true) {
        for q in list {
            if let m = method { states[q.id] = QSLState(sentDate: Date(), method: m, ignored: false) }
            else { states[q.id] = QSLState(sentDate: nil, method: nil, ignored: false) }
        }
        if saveNow { save() }
    }

    /// Marks every QSO still "to send" made before today (local midnight) as already sent.
    func confirmAndMarkOldAsSent() {
        let cutoff = Calendar.current.startOfDay(for: Date())
        let old = qsos.filter { q in status(q).isPending && (q.date.map { $0 < cutoff } ?? false) }
        guard !old.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = String(format: L("confirm.markOld"), old.count)
        alert.informativeText = L("confirm.markOldInfo")
        alert.addButton(withTitle: L("act.markSent"))
        alert.addButton(withTitle: L("cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        for q in old {
            states[q.id] = QSLState(sentDate: q.date ?? Date(), method: .manual, ignored: false)
        }
        addLog(String(format: L("log.markedOld"), old.count))
        save()
    }

    func ignore(_ list: [QSO]) {
        for q in list { states[q.id] = QSLState(sentDate: nil, method: nil, ignored: true) }
        save()
    }

    // MARK: - Automatic mode

    func restartAuto() {
        autoTask?.cancel()
        autoTask = nil
        nextAutoRun = nil
        guard settings.autoMode else { return }
        autoTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.runAutoCycle()
                let minutes = max(5, self.settings.autoInterval)
                self.nextAutoRun = Date().addingTimeInterval(Double(minutes) * 60)
                try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            }
        }
    }

    func runAutoCycle() async {
        guard !busy else { return }
        addLog(L("log.autoStart"))
        await sync()
        let since = settings.autoSince
        let targets = qsos.filter { q in
            status(q).isPending && (q.date.map { $0 >= since } ?? false)
        }
        if !targets.isEmpty { await sendEmails(targets, automatic: true) }
    }
}
