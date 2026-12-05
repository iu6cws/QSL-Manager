import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@MainActor
func showAbout() {
    let credits = NSMutableAttributedString()
    let center = NSMutableParagraphStyle(); center.alignment = .center
    credits.append(NSAttributedString(string: "Made with AI Claude by ",
        attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: center]))
    credits.append(NSAttributedString(string: "IU6CWS",
        attributes: [.font: NSFont.boldSystemFont(ofSize: 11),
                     .foregroundColor: NSColor(red: 1.0, green: 0.435, blue: 0.38, alpha: 1), .paragraphStyle: center]))
    credits.append(NSAttributedString(string: "\nQRZ.com sync · QSL e-mail & print · 73!",
        attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.tertiaryLabelColor, .paragraphStyle: center]))
    NSApp.orderFrontStandardAboutPanel(options: [
        .applicationName: "QSL Manager",
        .applicationVersion: "1.0.2",
        .version: "",
        .credits: credits,
        NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "© 2026 IU6CWS – Made with AI Claude",
    ])
    NSApp.activate(ignoringOtherApps: true)
}

@main
struct QSLManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var settings = AppSettings.shared
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup("QSL Manager") {
            ContentView()
                .environmentObject(store)
                .environmentObject(settings)
                .frame(minWidth: 1320, minHeight: 720)
                .id(settings.language)   // rebuild the UI when the language changes
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L10n.lang == "it" ? "Informazioni su QSL Manager" : "About QSL Manager") { showAbout() }
            }
            CommandMenu(L("menu.qsl")) {
                Button(L("act.sync")) { Task { await store.sync() } }
                    .keyboardShortcut("r", modifiers: .command)
                Button(L("act.runAutoNow")) { Task { await store.runAutoCycle() } }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Divider()
                Button(L("act.markOld")) { store.confirmAndMarkOldAsSent() }
                Divider()
                Toggle(L("act.auto"), isOn: Binding(
                    get: { settings.autoMode },
                    set: { settings.autoMode = $0; store.restartAuto() }))
                Divider()
                Picker(L("menu.language"), selection: $settings.language) {
                    Text("Italiano").tag("it")
                    Text("English").tag("en")
                }
            }
        }

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(settings)
                .id(settings.language)
        }
    }
}
