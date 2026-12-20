import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        TabView {
            general.tabItem { Label(L("set.general"), systemImage: "gearshape") }
            sources.tabItem { Label(L("set.sources"), systemImage: "tray.2") }
            qrz.tabItem { Label(L("set.qrz"), systemImage: "antenna.radiowaves.left.and.right") }
            card.tabItem { Label(L("set.card"), systemImage: "rectangle.on.rectangle") }
            email.tabItem { Label(L("set.email"), systemImage: "envelope") }
            auto.tabItem { Label(L("set.auto"), systemImage: "bolt.horizontal.circle") }
        }
        .frame(width: 760)
        .padding(.top, 6)
    }

    // MARK: General

    private var general: some View {
        Form {
            Picker(L("set.language"), selection: $settings.language) {
                Text("Italiano").tag("it")
                Text("English").tag("en")
            }
            Toggle(L("set.honorQRZ"), isOn: $settings.honorQRZSent)
            Toggle(L("upd.auto"), isOn: $settings.checkUpdates)
            HStack {
                Text("QSL Manager v\(Updater.appVersion)").foregroundStyle(.secondary)
                Spacer()
                Button(L("upd.checkNow")) { Task { await Updater.shared.check(manual: true) } }
            }
        }
        .formStyle(.grouped)
        .frame(height: 260)
    }

    // MARK: QRZ

    // MARK: Log sources

    private var sources: some View {
        Form {
            Section {
                Text(L("src.intro")).font(.caption).foregroundStyle(.secondary)
                Toggle(L("src.qrz"), isOn: $settings.srcQRZ)
            }
            Section {
                Toggle(L("src.mldx"), isOn: $settings.srcMLDX)
                if settings.srcMLDX {
                    HStack {
                        Text(L("src.mldxPath"))
                        Spacer()
                        Text(settings.mldxPath).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Button(L("act.choose")) {
                            let p = NSOpenPanel()
                            p.allowsMultipleSelection = false
                            p.canChooseDirectories = false
                            p.directoryURL = URL(fileURLWithPath: MacLoggerDX.expanded(settings.mldxPath)).deletingLastPathComponent()
                            if p.runModal() == .OK, let url = p.url { settings.mldxPath = url.path }
                        }
                    }
                    Text(L("src.mldxHelp")).font(.caption).foregroundStyle(.secondary)
                }
            }
            .onChange(of: settings.srcMLDX) { _, _ in store.restartMLDXWatch() }
            Section {
                Toggle(L("src.lotw"), isOn: $settings.srcLoTW)
                if settings.srcLoTW {
                    TextField(L("src.lotwUser"), text: $settings.lotwUser)
                    SecureField(L("src.lotwPass"), text: $settings.lotwPassword)
                    Text(L("src.lotwHelp")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle(L("src.eqsl"), isOn: $settings.srcEQSL)
                if settings.srcEQSL {
                    TextField(L("src.eqslUser"), text: $settings.eqslUser)
                    SecureField(L("src.eqslPass"), text: $settings.eqslPassword)
                    TextField(L("src.eqslNick"), text: $settings.eqslNick)
                    Text(L("src.eqslHelp")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle(L("src.file"), isOn: $settings.srcFile)
                if settings.srcFile {
                    HStack {
                        Text(settings.filePath.isEmpty ? L("set.none") : settings.filePath)
                            .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button(L("act.choose")) {
                            let p = NSOpenPanel()
                            p.allowsMultipleSelection = false
                            p.canChooseDirectories = false
                            if p.runModal() == .OK, let url = p.url { settings.filePath = url.path }
                        }
                    }
                    Text(L("src.fileHelp")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle(L("src.udp"), isOn: $settings.srcUDP)
                if settings.srcUDP {
                    TextField(L("src.udpPort"), value: $settings.udpPort, format: .number.grouping(.never))
                    Text(L("src.udpHelp")).font(.caption).foregroundStyle(.secondary)
                }
            }
            .onChange(of: settings.srcUDP) { _, _ in store.restartUDP() }
            .onChange(of: settings.udpPort) { _, _ in store.restartUDP() }
            Section {
                HStack {
                    Button(L("act.sync")) { Task { await store.sync() } }
                    Spacer()
                    if let last = store.log.last {
                        Text(last.text).font(.caption).foregroundStyle(last.isError ? Color.red : Color.secondary).lineLimit(2)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: 640)
    }

    private var qrz: some View {
        Form {
            Section {
                SecureField(L("set.apiKey"), text: $settings.qrzApiKey)
                Text(L("set.apiKeyHelp")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(L("act.testQRZ")) { Task { await store.testQRZ() } }
                    Button(L("act.sync")) { Task { await store.sync() } }
                    Spacer()
                    if let last = store.log.last { Text(last.text).font(.caption).foregroundStyle(last.isError ? Color.red : Color.secondary).lineLimit(1) }
                }
            }
            Section {
                TextField(L("set.xmlUser"), text: $settings.qrzUser)
                SecureField(L("set.xmlPass"), text: $settings.qrzPassword)
                Text(L("set.xmlHelp")).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(L("set.writeBack"), isOn: $settings.writeBackQRZ)
                Text(L("set.writeBackHelp")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(height: 470)
    }

    // MARK: Card

    private var card: some View {
        let sample = Self.sampleQSOs
        return HStack(alignment: .top, spacing: 0) {
            Form {
                Picker(L("set.style"), selection: $settings.cardStyle) {
                    Text(L("set.style.vintage")).tag("vintage")
                    Text(L("set.style.dx")).tag("dx")
                    Text(L("set.style.xmas")).tag("xmas")
                    Text(L("set.style.modern")).tag("modern")
                }
                if settings.cardStyle == "vintage" || settings.cardStyle == "modern" {
                    imageRow(L("set.front"), path: $settings.frontImagePath)
                    Text(L("set.frontHelp")).font(.caption).foregroundStyle(.secondary)
                }
                TextField(L("set.myCall"), text: $settings.myCall)
                Picker(L("set.flag"), selection: $settings.flagCountry) {
                    Text(L("set.flag.auto") + " – " + (Flags.country(forCall: settings.myCall).map { Flags.name($0) } ?? "?")).tag("")
                    Text(L("set.flag.none")).tag("none")
                    Divider()
                    ForEach(Flags.countries.map { $0.code }, id: \.self) { code in
                        Text(Flags.name(code)).tag(code)
                    }
                }
                if settings.cardStyle != "modern" {
                    TextField(L("set.headerLine"), text: $settings.headerLine)
                    TextField(L("set.slogan"), text: $settings.slogan)
                    TextField(L("set.tagline"), text: $settings.tagline)
                }
                TextField(L("set.opName"), text: $settings.opName)
                TextField(L("set.qthLine"), text: $settings.qthLine)
                TextField(L("set.locatorLine"), text: $settings.locatorLine)
                TextField(L("set.zonesLine"), text: $settings.zonesLine)
                TextField(L("set.stationLine"), text: $settings.stationLine)
                TextField(L("set.antennaLine"), text: $settings.antennaLine)
                TextField(L("set.footer"), text: $settings.footer)
                ColorPicker(L("set.accent"), selection: Binding(get: { Color(hex: settings.accentHex) },
                                                                 set: { settings.accentHex = $0.hexString }),
                            supportsOpacity: false)
                imageRow(L("set.bgImage"), path: $settings.bgImagePath)
                if !settings.bgImagePath.isEmpty {
                    Slider(value: $settings.bgVeil, in: 0...0.9) { Text(L("set.bgOpacity")) }
                }
                imageRow(L("set.photo"), path: $settings.photoPath)
            }
            .formStyle(.grouped)
            .frame(width: 400)

            VStack {
                Text(L("preview")).font(.headline)
                if let front = CardDesign.from(settings).front {
                    FrontView(image: front)
                        .scaleEffect(0.48, anchor: .topLeading)
                        .frame(width: CardView.size.width * 0.48, height: CardView.size.height * 0.48, alignment: .topLeading)
                        .shadow(radius: 3)
                }
                CardRenderer.view(design: CardDesign.from(settings), qsos: sample, toName: "John Smith")
                    .scaleEffect(0.48, anchor: .topLeading)
                    .frame(width: CardView.size.width * 0.48, height: CardView.size.height * 0.48, alignment: .topLeading)
                    .shadow(radius: 3)
                Spacer()
            }
            .padding()
        }
        .frame(height: 680)
    }

    static let sampleQSOs: [QSO] = [
        QSO(fields: ["call": "W1AW", "qso_date": "20261204", "time_on": "1742", "band": "20m", "freq": "14.025", "mode": "CW", "rst_sent": "599", "app_qrzlog_logid": "1"]),
        QSO(fields: ["call": "W1AW", "qso_date": "20261205", "time_on": "0812", "band": "15m", "freq": "21.074", "mode": "MFSK", "submode": "FT4", "rst_sent": "-08", "app_qrzlog_logid": "2"]),
    ]

    private func imageRow(_ title: String, path: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(path.wrappedValue.isEmpty ? L("set.none") : (path.wrappedValue as NSString).lastPathComponent)
                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            Button(L("act.choose")) {
                let p = NSOpenPanel()
                p.allowedContentTypes = [.image]
                p.allowsMultipleSelection = false
                if p.runModal() == .OK, let url = p.url { path.wrappedValue = url.path }
            }
            if !path.wrappedValue.isEmpty {
                Button(L("act.remove")) { path.wrappedValue = "" }
            }
        }
    }

    // MARK: E-mail

    private var email: some View {
        Form {
            Section {
                Picker(L("set.emailMethod"), selection: $settings.emailMethod) {
                    Text(L("set.method.mail")).tag("mail")
                    Text(L("set.method.smtp")).tag("smtp")
                }
            }
            Section {
                TextField(L("set.fromName"), text: $settings.fromName)
                TextField(L("set.fromEmail"), text: $settings.fromEmail)
                TextField(L("set.smtpHost"), text: $settings.smtpHost)
                HStack {
                    TextField(L("set.smtpPort"), value: $settings.smtpPort, format: .number.grouping(.never))
                    Picker(L("set.smtpSecurity"), selection: $settings.smtpSecurity) {
                        Text("SSL/TLS (465)").tag("ssl")
                        Text("STARTTLS (587)").tag("starttls")
                    }
                    .onChange(of: settings.smtpSecurity) { _, v in settings.smtpPort = v == "ssl" ? 465 : 587 }
                }
                TextField(L("set.smtpUser"), text: $settings.smtpUser)
                SecureField(L("set.smtpPass"), text: $settings.smtpPassword)
                Text(L("set.smtpHelp")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(L("act.testEmail")) { Task { await store.sendTestEmail() } }
                        .disabled(!settings.smtpConfigured)
                    Spacer()
                    if let last = store.log.last { Text(last.text).font(.caption).foregroundStyle(last.isError ? Color.red : Color.secondary).lineLimit(2) }
                }
            }
            Section {
                TextField(L("set.subject"), text: $settings.emailSubject)
                VStack(alignment: .leading) {
                    Text(L("set.body"))
                    TextEditor(text: $settings.emailBody)
                        .font(.body.monospaced())
                        .frame(height: 150)
                }
                Text(L("set.placeholders")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(height: 640)
    }

    // Day / month / year of "Only QSOs from", chosen from menus (no typing).
    private var daysInSinceMonth: Int {
        Calendar.current.range(of: .day, in: .month, for: settings.autoSince)?.count ?? 31
    }

    private func sinceBinding(_ part: Calendar.Component) -> Binding<Int> {
        Binding(
            get: { Calendar.current.component(part, from: settings.autoSince) },
            set: { value in
                let cal = Calendar.current
                var c = cal.dateComponents([.year, .month, .day], from: settings.autoSince)
                switch part {
                case .year: c.year = value
                case .month: c.month = value
                default: c.day = value
                }
                // Clamp the day so e.g. 31 March -> February becomes 28/29 February.
                var first = c; first.day = 1
                if let f = cal.date(from: first), let n = cal.range(of: .day, in: .month, for: f)?.count {
                    c.day = min(c.day ?? 1, n)
                }
                if let d = cal.date(from: c) { settings.autoSince = cal.startOfDay(for: d) }
            })
    }

    // MARK: Automatic

    private var auto: some View {
        Form {
            Section {
                Toggle(L("set.autoMode"), isOn: Binding(get: { settings.autoMode },
                                                        set: { settings.autoMode = $0; store.restartAuto() }))
                Text(L("set.autoHelp")).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Stepper(value: $settings.autoInterval, in: 5...240, step: 5) {
                    Text("\(L("set.autoInterval")): \(settings.autoInterval)")
                }
                LabeledContent(L("set.autoSince")) {
                    HStack(spacing: 6) {
                        Picker("", selection: sinceBinding(.day)) {
                            ForEach(1...daysInSinceMonth, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                        }.labelsHidden().frame(width: 64)
                        Picker("", selection: sinceBinding(.month)) {
                            ForEach(1...12, id: \.self) { m in
                                Text(Calendar.current.monthSymbols[m - 1].capitalized).tag(m)
                            }
                        }.labelsHidden().frame(width: 120)
                        Picker("", selection: sinceBinding(.year)) {
                            ForEach(Array((1980...Calendar.current.component(.year, from: Date())).reversed()), id: \.self) {
                                Text(String($0)).tag($0)
                            }
                        }.labelsHidden().frame(width: 80)
                    }
                }
                Stepper(value: $settings.autoMax, in: 1...200) {
                    Text("\(L("set.autoMax")): \(settings.autoMax)")
                }
                if !settings.smtpConfigured {
                    Label(L("log.autoNeedsSMTP"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            .onChange(of: settings.autoInterval) { _, _ in store.restartAuto() }
        }
        .formStyle(.grouped)
        .frame(height: 380)
    }
}
