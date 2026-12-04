import SwiftUI
import AppKit

final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private static let d = UserDefaults.standard

    private static func str(_ k: String, _ def: String) -> String { d.string(forKey: k) ?? def }
    private static func int(_ k: String, _ def: Int) -> Int { d.object(forKey: k) as? Int ?? def }
    private static func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }
    private static func dbl(_ k: String, _ def: Double) -> Double { d.object(forKey: k) as? Double ?? def }

    // General
    @Published var language: String { didSet { Self.d.set(language, forKey: "language") } }
    @Published var honorQRZSent: Bool { didSet { Self.d.set(honorQRZSent, forKey: "honorQRZSent") } }

    // QRZ
    @Published var qrzApiKey: String { didSet { Keychain.set(qrzApiKey, for: "qrzApiKey") } }
    @Published var qrzUser: String { didSet { Self.d.set(qrzUser, forKey: "qrzUser") } }
    @Published var qrzPassword: String { didSet { Keychain.set(qrzPassword, for: "qrzPassword") } }
    @Published var writeBackQRZ: Bool { didSet { Self.d.set(writeBackQRZ, forKey: "writeBackQRZ") } }

    // Card
    @Published var myCall: String { didSet { Self.d.set(myCall, forKey: "myCall") } }
    @Published var opName: String { didSet { Self.d.set(opName, forKey: "opName") } }
    @Published var qthLine: String { didSet { Self.d.set(qthLine, forKey: "qthLine") } }
    @Published var locatorLine: String { didSet { Self.d.set(locatorLine, forKey: "locatorLine") } }
    @Published var zonesLine: String { didSet { Self.d.set(zonesLine, forKey: "zonesLine") } }
    @Published var stationLine: String { didSet { Self.d.set(stationLine, forKey: "stationLine") } }
    @Published var antennaLine: String { didSet { Self.d.set(antennaLine, forKey: "antennaLine") } }
    @Published var footer: String { didSet { Self.d.set(footer, forKey: "footer") } }
    @Published var accentHex: String { didSet { Self.d.set(accentHex, forKey: "accentHex") } }
    @Published var bgImagePath: String { didSet { Self.d.set(bgImagePath, forKey: "bgImagePath") } }
    @Published var bgVeil: Double { didSet { Self.d.set(bgVeil, forKey: "bgVeil") } }
    @Published var photoPath: String { didSet { Self.d.set(photoPath, forKey: "photoPath") } }
    @Published var cardStyle: String { didSet { Self.d.set(cardStyle, forKey: "cardStyle") } }   // "vintage" | "modern"
    @Published var frontImagePath: String { didSet { Self.d.set(frontImagePath, forKey: "frontImagePath") } }
    @Published var headerLine: String { didSet { Self.d.set(headerLine, forKey: "headerLine") } }
    @Published var slogan: String { didSet { Self.d.set(slogan, forKey: "slogan") } }
    @Published var tagline: String { didSet { Self.d.set(tagline, forKey: "tagline") } }

    // E-mail
    @Published var emailMethod: String { didSet { Self.d.set(emailMethod, forKey: "emailMethod") } }   // "mail" | "smtp"
    @Published var fromName: String { didSet { Self.d.set(fromName, forKey: "fromName") } }
    @Published var fromEmail: String { didSet { Self.d.set(fromEmail, forKey: "fromEmail") } }
    @Published var smtpHost: String { didSet { Self.d.set(smtpHost, forKey: "smtpHost") } }
    @Published var smtpPort: Int { didSet { Self.d.set(smtpPort, forKey: "smtpPort") } }
    @Published var smtpSecurity: String { didSet { Self.d.set(smtpSecurity, forKey: "smtpSecurity") } } // "ssl" | "starttls"
    @Published var smtpUser: String { didSet { Self.d.set(smtpUser, forKey: "smtpUser") } }
    @Published var smtpPassword: String { didSet { Keychain.set(smtpPassword, for: "smtpPassword") } }
    @Published var emailSubject: String { didSet { Self.d.set(emailSubject, forKey: "emailSubject") } }
    @Published var emailBody: String { didSet { Self.d.set(emailBody, forKey: "emailBody") } }

    // Automatic
    @Published var autoMode: Bool { didSet { Self.d.set(autoMode, forKey: "autoMode") } }
    @Published var autoInterval: Int { didSet { Self.d.set(autoInterval, forKey: "autoInterval") } }
    @Published var autoSince: Date { didSet { Self.d.set(autoSince.timeIntervalSince1970, forKey: "autoSince") } }
    @Published var autoMax: Int { didSet { Self.d.set(autoMax, forKey: "autoMax") } }

    static let defaultBody = """
    Dear {NAME},

    thank you very much for our QSO! Attached you will find my QSL card confirming our contact:

    {QSOS}

    Hope to meet you again on the air.

    73 de {OPNAME} {MYCALL}
    """

    private init() {
        language = Self.str("language", "it")
        honorQRZSent = Self.bool("honorQRZSent", true)

        qrzApiKey = Keychain.get("qrzApiKey")
        qrzUser = Self.str("qrzUser", "IU6CWS")
        qrzPassword = Keychain.get("qrzPassword")
        writeBackQRZ = Self.bool("writeBackQRZ", false)

        myCall = Self.str("myCall", "IU6CWS")
        opName = Self.str("opName", "Damian")
        qthLine = Self.str("qthLine", "Cupello (CH) – Italia")
        locatorLine = Self.str("locatorLine", "Locator JN72IB · 330 m a.s.l.")
        zonesLine = Self.str("zonesLine", "CQ Zone 15 · ITU Zone 28")
        stationLine = Self.str("stationLine", "Rig: Yaesu FTDX101MP · Icom IC-7300 · Amp: SPE Expert 1.5K-FA")
        antennaLine = Self.str("antennaLine", "Ant: LZA10-5 · Windom 40/80 m")
        footer = Self.str("footer", "73 de Damian")
        accentHex = Self.str("accentHex", "#8B1E1E")
        bgImagePath = Self.str("bgImagePath", "")
        bgVeil = Self.dbl("bgVeil", 0.55)
        photoPath = Self.str("photoPath", "")
        cardStyle = Self.str("cardStyle", "vintage")
        frontImagePath = Self.str("frontImagePath", Self.defaultFrontPath())
        headerLine = Self.str("headerLine", "ITALIAN AMATEUR RADIO STATION")
        slogan = Self.str("slogan", "From Abruzzo to the World!")
        tagline = Self.str("tagline", "HF • DX • FRIENDSHIP • WORLDWIDE")

        emailMethod = Self.str("emailMethod", "mail")
        fromName = Self.str("fromName", "Damian IU6CWS")
        fromEmail = Self.str("fromEmail", "")
        smtpHost = Self.str("smtpHost", "smtp.gmail.com")
        smtpPort = Self.int("smtpPort", 465)
        smtpSecurity = Self.str("smtpSecurity", "ssl")
        smtpUser = Self.str("smtpUser", "")
        smtpPassword = Keychain.get("smtpPassword")
        emailSubject = Self.str("emailSubject", "QSL {MYCALL} - {CALL}")
        emailBody = Self.str("emailBody", Self.defaultBody)

        autoMode = Self.bool("autoMode", false)
        autoInterval = Self.int("autoInterval", 15)
        let since = Self.d.object(forKey: "autoSince") as? Double
        autoSince = since.map { Date(timeIntervalSince1970: $0) } ?? Calendar.current.startOfDay(for: Date())
        autoMax = Self.int("autoMax", 20)
    }

    /// Front illustration: copy saved in Application Support, else the one in the project folder.
    static func defaultFrontPath() -> String {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("QSLManager/QSL_Fronte_IU6CWS.png").path
        if fm.fileExists(atPath: support) { return support }
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent("QSL_Fronte_IU6CWS.png").path ?? "",
            "/Volumes/SSD512Gb/GhitHub/Work/QSL-Manager/Resources/QSL_Fronte_IU6CWS.png",
        ]
        return candidates.first { !$0.isEmpty && fm.fileExists(atPath: $0) } ?? ""
    }

    var smtpConfigured: Bool { !smtpHost.isEmpty && !smtpUser.isEmpty && !smtpPassword.isEmpty && !fromEmail.isEmpty }

    var accent: Color {
        get { Color(hex: accentHex) }
        set { accentHex = newValue.hexString }
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0x1F4E79
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255,
                  opacity: 1)
    }

    var hexString: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "#1F4E79" }
        return String(format: "#%02X%02X%02X",
                      Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()),
                      Int((c.blueComponent * 255).rounded()))
    }
}
