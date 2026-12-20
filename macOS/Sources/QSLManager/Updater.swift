import SwiftUI
import AppKit
import UserNotifications

/// Checks GitHub for a newer release of QSL Manager and notifies the user.
/// One release holds both platforms, so the version is read from the macOS zip name
/// (QSLManager-1.3.0-macOS-arm64.zip), falling back to the tag.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    static let releasesAPI = URL(string: "https://api.github.com/repos/iu6cws/QSL-Manager/releases/latest")!
    static let releasesPage = "https://github.com/iu6cws/QSL-Manager/releases"

    /// Version of this build (from Info.plist).
    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.0"
    }

    struct Release: Equatable {
        let version: String
        let url: URL
    }

    @Published private(set) var available: Release?
    private var timer: Timer?
    private var notified: String?

    /// Starts the daily check (first one a few seconds after launch).
    func start() {
        guard timer == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            Task { await self?.check(manual: false) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.check(manual: false) }
        }
    }

    /// manual = from the menu: always shows the result in an alert.
    func check(manual: Bool) async {
        if !manual && !AppSettings.shared.checkUpdates { return }
        do {
            let rel = try await Self.fetchLatest()
            if Self.isNewer(rel.version, than: Self.appVersion) {
                available = rel
                if manual {
                    showAlert(rel)
                } else if notified != rel.version {
                    notified = rel.version
                    notify(rel)
                }
            } else {
                available = nil
                if manual {
                    let a = NSAlert()
                    a.messageText = L("upd.noneTitle")
                    a.informativeText = String(format: L("upd.none"), Self.appVersion)
                    a.runModal()
                }
            }
        } catch {
            if manual {
                let a = NSAlert()
                a.alertStyle = .warning
                a.messageText = L("upd.errorTitle")
                a.informativeText = error.localizedDescription
                a.runModal()
            }
        }
    }

    func openDownload() {
        NSWorkspace.shared.open(available?.url ?? URL(string: Self.releasesPage)!)
    }

    // MARK: - GitHub

    private struct GHRelease: Decodable {
        struct Asset: Decodable { let name: String }
        let tag_name: String
        let html_url: String
        let assets: [Asset]
    }

    static func fetchLatest() async throws -> Release {
        var req = URLRequest(url: releasesAPI, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("QSLManager/\(appVersion)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw NSError(domain: "QSLManager", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "GitHub HTTP \(http.statusCode)"])
        }
        let rel = try JSONDecoder().decode(GHRelease.self, from: data)
        var version = rel.tag_name.hasPrefix("v") ? String(rel.tag_name.dropFirst()) : rel.tag_name
        for a in rel.assets {
            if let v = macVersion(inAssetName: a.name) { version = v; break }
        }
        let url = rel.html_url.hasPrefix(releasesPage) ? URL(string: rel.html_url)! : URL(string: releasesPage)!
        return Release(version: version, url: url)
    }

    /// "QSLManager-1.3.0-macOS-arm64.zip" → "1.3.0"
    static func macVersion(inAssetName name: String) -> String? {
        guard name.lowercased().hasPrefix("qslmanager-"),
              let r = name.range(of: "-macos", options: .caseInsensitive) else { return nil }
        let start = name.index(name.startIndex, offsetBy: "QSLManager-".count)
        guard start <= r.lowerBound else { return nil }
        let v = name[start..<r.lowerBound]
        return v.allSatisfy({ $0.isNumber || $0 == "." }) && !v.isEmpty ? String(v) : nil
    }

    /// "1.10.0" is newer than "1.9.2".
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            (s.hasPrefix("v") ? String(s.dropFirst()) : s).split(separator: ".").map { Int($0) ?? 0 }
        }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    // MARK: - Notifying

    private func showAlert(_ rel: Release) {
        let a = NSAlert()
        a.messageText = String(format: L("upd.title"), rel.version)
        a.informativeText = String(format: L("upd.text"), Self.appVersion)
        a.addButton(withTitle: L("upd.download"))
        a.addButton(withTitle: L("upd.later"))
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { openDownload() }
    }

    /// System notification (only for a real app bundle; the in-app banner is always shown).
    private func notify(_ rel: Release) {
        guard Bundle.main.bundleIdentifier != nil, Bundle.main.bundleURL.pathExtension == "app" else { return }
        let body = String(format: L("upd.title"), rel.version)
        let id = "qslm-update-\(rel.version)"
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "QSL Manager"
            content.body = body
            content.sound = .default
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }
}

/// Banner shown at the top of the main window when a newer version exists.
struct UpdateBanner: View {
    @ObservedObject var updater = Updater.shared

    var body: some View {
        if let rel = updater.available {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 16)).foregroundStyle(.white)
                Text(String(format: L("upd.title"), rel.version))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                Spacer(minLength: 8)
                Button(L("upd.download")) { updater.openDownload() }
                    .buttonStyle(.borderedProminent).tint(.white.opacity(0.25)).controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color(hex: "#21A35A"))
        }
    }
}
