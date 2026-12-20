import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        Task { @MainActor in Updater.shared.start() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Set by the main window; reopens it after it has been closed.
    @MainActor static var openMainWindow: (() -> Void)?

    /// Click on the Dock icon: bring back the main window (minimised, hidden or closed).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppDelegate.showMainWindow()
        return false
    }

    @MainActor
    static func showMainWindow() {
        let mains = NSApp.windows.filter { $0.identifier?.rawValue.hasPrefix("main") == true }
        if let w = mains.first(where: { $0.isMiniaturized }) ?? mains.first(where: { $0.isVisible }) {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Captures SwiftUI's openWindow action so the AppDelegate can reopen the main window.
private struct OpenWindowCatcher: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onAppear { AppDelegate.openMainWindow = { openWindow(id: "main") } }
    }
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
        .applicationVersion: Updater.appVersion,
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
        WindowGroup("QSL Manager", id: "main") {
            ContentView()
                .background(OpenWindowCatcher())
                .environmentObject(store)
                .environmentObject(settings)
                .frame(minWidth: 1320, minHeight: 720)
                .id(settings.language)   // rebuild the UI when the language changes
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L10n.lang == "it" ? "Informazioni su QSL Manager" : "About QSL Manager") { showAbout() }
                Button(L("upd.menu")) { Task { await Updater.shared.check(manual: true) } }
                Button("☕ Buy me a Coffee…") { NSWorkspace.shared.open(kofiURL) }
            }
            CommandGroup(before: .windowList) {
                Button("QSL Manager") { AppDelegate.showMainWindow() }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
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
