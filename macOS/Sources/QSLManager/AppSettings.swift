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
    @Published var cardStyle: String { didSet { Self.d.set(cardStyle, forKey: "cardStyle") } }   // "vintage" | "modern" | "dx" | "xmas"
    @Published var checkUpdates: Bool { didSet { Self.d.set(checkUpdates, forKey: "checkUpdates") } }
    @Published var flagCountry: String { didSet { Self.d.set(flagCountry, forKey: "flagCountry") } }   // "" auto | ISO code | "none"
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

    // Log sources
    @Published var srcQRZ: Bool { didSet { Self.d.set(srcQRZ, forKey: "srcQRZ") } }
    @Published var srcMLDX: Bool { didSet { Self.d.set(srcMLDX, forKey: "srcMLDX") } }
    @Published var mldxPath: String { didSet { Self.d.set(mldxPath, forKey: "mldxPath") } }
    @Published var srcLoTW: Bool { didSet { Self.d.set(srcLoTW, forKey: "srcLoTW") } }
    @Published var lotwUser: String { didSet { Self.d.set(lotwUser, forKey: "lotwUser") } }
    @Published var lotwPassword: String { didSet { Keychain.set(lotwPassword, for: "lotwPassword") } }
    @Published var srcEQSL: Bool { didSet { Self.d.set(srcEQSL, forKey: "srcEQSL") } }
    @Published var eqslUser: String { didSet { Self.d.set(eqslUser, forKey: "eqslUser") } }
    @Published var eqslPassword: String { didSet { Keychain.set(eqslPassword, for: "eqslPassword") } }
    @Published var eqslNick: String { didSet { Self.d.set(eqslNick, forKey: "eqslNick") } }
    @Published var srcFile: Bool { didSet { Self.d.set(srcFile, forKey: "srcFile") } }
    @Published var filePath: String { didSet { Self.d.set(filePath, forKey: "filePath") } }
    @Published var srcUDP: Bool { didSet { Self.d.set(srcUDP, forKey: "srcUDP") } }
    @Published var udpPort: Int { didSet { Self.d.set(udpPort, forKey: "udpPort") } }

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
        qrzUser = Self.str("qrzUser", "")
        qrzPassword = Keychain.get("qrzPassword")
        writeBackQRZ = Self.bool("writeBackQRZ", false)

        myCall = Self.str("myCall", "")
        opName = Self.str("opName", "")
        qthLine = Self.str("qthLine", "")
        locatorLine = Self.str("locatorLine", "")
        zonesLine = Self.str("zonesLine", "")
        stationLine = Self.str("stationLine", "")
        antennaLine = Self.str("antennaLine", "")
        footer = Self.str("footer", "")
        accentHex = Self.str("accentHex", "#8B1E1E")
        bgImagePath = Self.str("bgImagePath", "")
        bgVeil = Self.dbl("bgVeil", 0.55)
        photoPath = Self.str("photoPath", "")
        cardStyle = Self.str("cardStyle", "vintage")
        flagCountry = Self.str("flagCountry", "")
        checkUpdates = Self.bool("checkUpdates", true)
        frontImagePath = Self.str("frontImagePath", Self.defaultFrontPath())
        headerLine = Self.str("headerLine", "ITALIAN AMATEUR RADIO STATION")
        slogan = Self.str("slogan", "")
        tagline = Self.str("tagline", "HF • DX • FRIENDSHIP • WORLDWIDE")

        emailMethod = Self.str("emailMethod", "mail")
        fromName = Self.str("fromName", "")
        fromEmail = Self.str("fromEmail", "")
        smtpHost = Self.str("smtpHost", "smtp.gmail.com")
        smtpPort = Self.int("smtpPort", 465)
        smtpSecurity = Self.str("smtpSecurity", "ssl")
        smtpUser = Self.str("smtpUser", "")
        smtpPassword = Keychain.get("smtpPassword")
        emailSubject = Self.str("emailSubject", "QSL {MYCALL} - {CALL}")
        emailBody = Self.str("emailBody", Self.defaultBody)

        srcQRZ = Self.bool("srcQRZ", true)
        srcMLDX = Self.bool("srcMLDX", false)
        mldxPath = Self.str("mldxPath", MacLoggerDX.defaultPath)
        srcLoTW = Self.bool("srcLoTW", false)
        lotwUser = Self.str("lotwUser", "")
        lotwPassword = Keychain.get("lotwPassword")
        srcEQSL = Self.bool("srcEQSL", false)
        eqslUser = Self.str("eqslUser", "")
        eqslPassword = Keychain.get("eqslPassword")
        eqslNick = Self.str("eqslNick", "")
        srcFile = Self.bool("srcFile", false)
        filePath = Self.str("filePath", "")
        srcUDP = Self.bool("srcUDP", false)
        udpPort = Self.int("udpPort", 2333)

        autoMode = Self.bool("autoMode", false)
        autoInterval = Self.int("autoInterval", 15)
        let since = Self.d.object(forKey: "autoSince") as? Double
        autoSince = since.map { Date(timeIntervalSince1970: $0) } ?? Calendar.current.startOfDay(for: Date())
        autoMax = Self.int("autoMax", 20)
    }

    /// Front illustration: a copy saved earlier in Application Support, else the classic QSL front in the app bundle.
    static func defaultFrontPath() -> String {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("QSLManager/QSL_Fronte_IU6CWS.png").path
        if fm.fileExists(atPath: support) { return support }
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("QSL_Front_Classic.png").path ?? ""
        return !bundled.isEmpty && fm.fileExists(atPath: bundled) ? bundled : ""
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
