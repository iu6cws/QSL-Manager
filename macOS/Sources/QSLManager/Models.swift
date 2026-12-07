import Foundation

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// One QSO from the log sources (QRZ.com, LoTW, eQSL, ADIF file, UDP). Fields are ADIF names in lowercase.
struct QSO: Identifiable, Codable, Hashable {
    var id: String
    var fields: [String: String]

    init(fields: [String: String]) {
        self.fields = fields
        id = QSOKey.key(fields)
    }

    var call: String { (fields["call"] ?? "").uppercased() }
    var baseCall: String { QSO.baseCall(call) }
    var qsoDate: String { fields["qso_date"] ?? "" }
    var timeOn: String { fields["time_on"] ?? "" }
    var band: String { (fields["band"] ?? "").lowercased() }
    var mode: String {
        if let sub = fields["submode"], !sub.isEmpty { return sub.uppercased() }
        return (fields["mode"] ?? "").uppercased()
    }
    var rstSent: String { fields["rst_sent"] ?? "" }
    var rstRcvd: String { fields["rst_rcvd"] ?? "" }
    var name: String { fields["name"] ?? "" }
    var adifEmail: String { (fields["email"] ?? "").trimmingCharacters(in: .whitespaces) }
    var sortKey: String { qsoDate + timeOn }

    var freqMHz: String {
        guard let f = fields["freq"], let d = Double(f) else { return "" }
        return String(format: "%.3f", d)
    }

    var displayDate: String {
        guard qsoDate.count == 8 else { return qsoDate }
        let y = qsoDate.prefix(4), m = qsoDate.dropFirst(4).prefix(2), d = qsoDate.suffix(2)
        return "\(d)/\(m)/\(y)"
    }

    /// Card style date, e.g. 04 DEC 2026
    var cardDate: String {
        guard qsoDate.count == 8, let mi = Int(qsoDate.dropFirst(4).prefix(2)), (1...12).contains(mi) else { return qsoDate }
        let months = ["JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC"]
        return "\(qsoDate.suffix(2)) \(months[mi-1]) \(qsoDate.prefix(4))"
    }

    var displayTime: String {
        guard timeOn.count >= 4 else { return timeOn }
        return "\(timeOn.prefix(2)):\(timeOn.dropFirst(2).prefix(2))"
    }

    var date: Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMddHHmm"
        return f.date(from: qsoDate + String((timeOn + "0000").prefix(4)))
    }

    /// QSO confirmed by the other station (QRZ confirmation, paper QSL or LoTW).
    var confirmed: Bool {
        (fields["app_qrzlog_status"] ?? "").uppercased() == "C"
            || (fields["qsl_rcvd"] ?? "").uppercased() == "Y"
            || (fields["lotw_qsl_rcvd"] ?? "").uppercased() == "Y"
            || (fields["eqsl_qsl_rcvd"] ?? "").uppercased() == "Y"
    }

    /// Log sources of the QSO: qrz, lotw, eqsl, file, udp (joined with "+").
    var sources: [String] {
        let s = fields["app_qslm_src"] ?? ""
        return s.isEmpty ? ["qrz"] : s.split(separator: "+").map(String.init)
    }

    var qrzMarkedSent: Bool { (fields["qsl_sent"] ?? "").uppercased() == "Y" }

    static func baseCall(_ call: String) -> String {
        let parts = call.uppercased().split(separator: "/").map(String.init)
        return parts.max(by: { $0.count < $1.count }) ?? call.uppercased()
    }
}

enum SendMethod: String, Codable {
    case email, print, manual
}

struct QSLState: Codable {
    var sentDate: Date?
    var method: SendMethod?
    var ignored: Bool = false
}

struct ContactInfo: Codable {
    var email: String?
    var name: String?
    var lookedUp: Date?
}

struct LogEntry: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var text: String
    var isError = false
}

enum QSLStatus {
    case pending, sentEmail(Date), sentPrint(Date), sentManual(Date), sentQRZ, ignored

    var isPending: Bool { if case .pending = self { return true }; return false }

    var label: String {
        let df = DateFormatter(); df.dateStyle = .short; df.timeStyle = .none
        switch self {
        case .pending: return L("st.pending")
        case .sentEmail(let d): return L("st.email") + " " + df.string(from: d)
        case .sentPrint(let d): return L("st.print") + " " + df.string(from: d)
        case .sentManual(let d): return L("st.manual") + " " + df.string(from: d)
        case .sentQRZ: return L("st.qrz")
        case .ignored: return L("st.ignored")
        }
    }

    var symbol: String {
        switch self {
        case .pending: return "clock"
        case .sentEmail: return "envelope.fill"
        case .sentPrint: return "printer.fill"
        case .sentManual, .sentQRZ: return "checkmark.circle.fill"
        case .ignored: return "nosign"
        }
    }
}

enum Filter: String, CaseIterable, Identifiable {
    case pending, noEmail, sentEmail, sentPrint, sentQRZ, ignored, all
    var id: String { rawValue }
    var title: String { L("filter." + rawValue) }
    var symbol: String {
        switch self {
        case .pending: return "tray.full"
        case .noEmail: return "envelope.badge.shield.half.filled"
        case .sentEmail: return "envelope"
        case .sentPrint: return "printer"
        case .sentQRZ: return "checkmark.seal"
        case .ignored: return "nosign"
        case .all: return "list.bullet"
        }
    }
}
