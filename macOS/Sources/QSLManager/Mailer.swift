import Foundation
import AppKit

struct Attachment {
    var filename: String
    var data: Data
    var mime: String
}

enum Mailer {
    // MARK: - MIME

    private static func encodeHeader(_ s: String) -> String {
        if s.allSatisfy({ $0.isASCII }) { return s }
        return "=?UTF-8?B?\(Data(s.utf8).base64EncodedString())?="
    }

    static func buildMessage(fromName: String, from: String, to: String, subject: String,
                             body: String, attachments: [Attachment]) -> Data {
        let boundary = "QSL-\(UUID().uuidString)"
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        let domain = from.split(separator: "@").last.map(String.init) ?? "qslmanager.local"
        let b64: (Data) -> String = { $0.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]) }

        var lines: [String] = [
            "From: \(encodeHeader(fromName)) <\(from)>",
            "To: <\(to)>",
            "Subject: \(encodeHeader(subject))",
            "Date: \(df.string(from: Date()))",
            "Message-ID: <\(UUID().uuidString)@\(domain)>",
            "MIME-Version: 1.0",
            "X-Mailer: QSL Manager",
            "Content-Type: multipart/mixed; boundary=\"\(boundary)\"",
            "",
            "--\(boundary)",
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: base64",
            "",
            b64(Data(body.replacingOccurrences(of: "\n", with: "\r\n").utf8)),
        ]
        for a in attachments {
            lines += [
                "--\(boundary)",
                "Content-Type: \(a.mime); name=\"\(a.filename)\"",
                "Content-Transfer-Encoding: base64",
                "Content-Disposition: attachment; filename=\"\(a.filename)\"",
                "",
                b64(a.data),
            ]
        }
        lines += ["--\(boundary)--", ""]
        return Data(lines.joined(separator: "\r\n").utf8)
    }

    // MARK: - SMTP via the system curl

    struct SMTPConfig {
        var host: String
        var port: Int
        var security: String   // ssl | starttls
        var user: String
        var password: String
        var from: String
        var fromName: String
    }

    private static func q(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    static func sendSMTP(_ cfg: SMTPConfig, to: String, subject: String, body: String, attachments: [Attachment]) async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("qslmgr-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let eml = dir.appendingPathComponent("message.eml")
        try buildMessage(fromName: cfg.fromName, from: cfg.from, to: to, subject: subject,
                         body: body, attachments: attachments).write(to: eml)

        let scheme = cfg.security == "ssl" ? "smtps" : "smtp"
        let conf = [
            "url = \(q("\(scheme)://\(cfg.host):\(cfg.port)"))",
            "ssl-reqd",
            "user = \(q("\(cfg.user):\(cfg.password)"))",
            "mail-from = \(q(cfg.from))",
            "mail-rcpt = \(q(to))",
            "upload-file = \(q(eml.path))",
            "connect-timeout = 30",
            "max-time = 180",
            "silent",
            "show-error",
        ].joined(separator: "\n") + "\n"
        let confURL = dir.appendingPathComponent("curl.conf")
        FileManager.default.createFile(atPath: confURL.path, contents: Data(conf.utf8),
                                       attributes: [.posixPermissions: 0o600])

        let (status, err) = try await run("/usr/bin/curl", ["-K", confURL.path])
        if status != 0 {
            var msg = "SMTP (curl \(status)): \(err.trimmingCharacters(in: .whitespacesAndNewlines))"
            if status == 67 { msg += " – " + L("smtp.loginHint") }
            throw AppError(msg)
        }
    }

    private static func run(_ exe: String, _ args: [String]) async throws -> (Int32, String) {
        try await withCheckedThrowingContinuation { cont in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = args
            let errPipe = Pipe()
            p.standardError = errPipe
            p.standardOutput = FileHandle.nullDevice
            p.terminationHandler = { proc in
                let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                cont.resume(returning: (proc.terminationStatus, String(decoding: data, as: UTF8.self)))
            }
            do { try p.run() } catch { cont.resume(throwing: error) }
        }
    }

    // MARK: - Mail.app compose (manual)

    @MainActor
    static func compose(to: String, subject: String, body: String, attachments: [Attachment]) throws {
        guard let service = NSSharingService(named: .composeEmail) else {
            throw AppError("Mail non disponibile / Mail not available")
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("QSL-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var items: [Any] = [body as NSString]
        for a in attachments {
            let url = dir.appendingPathComponent(a.filename)
            try a.data.write(to: url)
            items.append(url as NSURL)
        }
        service.recipients = [to]
        service.subject = subject
        guard service.canPerform(withItems: items) else { throw AppError("Mail: cannot compose") }
        service.perform(withItems: items)
    }
}
