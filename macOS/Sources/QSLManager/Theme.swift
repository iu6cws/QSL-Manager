import SwiftUI
import AppKit

// MARK: - Palette

enum Theme {
    static let navy = Color(hex: "#1F3A5F")
    static let red = Color(hex: "#B3261E")
    /// Bright coral used for callsigns and titles: readable on dark and light backgrounds.
    static let callsign = Color(hex: "#FF6F61")
    static let utc = Color(hex: "#FF8A80")
    static let sync = Color(hex: "#2F80ED")
    static let select = Color(hex: "#27AE60")
    static let lookup = Color(hex: "#00A3A3")
    static let email = Color(hex: "#F2994A")
    static let print = Color(hex: "#9B51E0")
    static let mark = Color(hex: "#5B6CFF")
    static let auto = Color(hex: "#21C262")
    static let settings = Color(hex: "#8E8E93")

    static func sourceName(_ s: String) -> String {
        ["qrz": "QRZ", "mldx": "MLDX", "lotw": "LoTW", "eqsl": "eQSL", "file": "ADIF", "udp": "UDP"][s] ?? s.uppercased()
    }

    static func sourceColor(_ s: String) -> Color {
        switch s {
        case "lotw": return select
        case "eqsl": return email
        case "file": return print
        case "udp": return lookup
        case "mldx": return Color(hex: "#E2B93B")
        default: return sync
        }
    }

    static func band(_ b: String) -> Color {
        switch b.lowercased() {
        case "160m": return Color(hex: "#8D6E63")
        case "80m": return Color(hex: "#E53935")
        case "60m": return Color(hex: "#EC407A")
        case "40m": return Color(hex: "#7E57C2")
        case "30m": return Color(hex: "#26A69A")
        case "20m": return Color(hex: "#1E88E5")
        case "17m": return Color(hex: "#00ACC1")
        case "15m": return Color(hex: "#43A047")
        case "12m": return Color(hex: "#7CB342")
        case "10m": return Color(hex: "#FB8C00")
        case "6m": return Color(hex: "#FDD835")
        case "2m", "70cm": return Color(hex: "#78909C")
        default: return .gray
        }
    }
}

extension Filter {
    var color: Color {
        switch self {
        case .pending: return Color(hex: "#F2994A")
        case .noEmail: return Color(hex: "#EB5757")
        case .sentEmail: return Color(hex: "#2F80ED")
        case .sentPrint: return Color(hex: "#9B51E0")
        case .sentQRZ: return Color(hex: "#27AE60")
        case .ignored: return Color(hex: "#8E8E93")
        case .all: return Color(hex: "#00A3A3")
        }
    }
}

extension QSLStatus {
    var color: Color {
        switch self {
        case .pending: return Filter.pending.color
        case .sentEmail: return Filter.sentEmail.color
        case .sentPrint, .sentManual: return Filter.sentPrint.color
        case .sentQRZ: return Filter.sentQRZ.color
        case .ignored: return Filter.ignored.color
        }
    }
}

// MARK: - Components

/// Coloured pill button. `active` highlights it (busy sync, open menu, toggle on).
/// `toggle` marks an on/off button (e.g. Automatic): when off it is drawn neutral grey.
struct PillButton: View {
    let title: String?
    let symbol: String
    let color: Color
    var active = false
    var toggle = false
    var spinning = false
    var help: String? = nil
    let action: () -> Void

    @State private var hover = false

    var body: some View {
        Button(action: action) {
            PillLabel(title: title, symbol: symbol, color: color, active: active, toggle: toggle,
                      spinning: spinning, hover: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help ?? title ?? "")
    }
}

/// High-contrast pill: solid, slightly darkened fill with white text and icon
/// (contrast ≥ 4.5:1). Disabled pills are solid neutral grey with readable grey text
/// instead of being faded out with opacity.
struct PillLabel: View {
    let title: String?
    let symbol: String
    let color: Color
    var active = false
    var toggle = false
    var spinning = false
    var hover = false

    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    private static let neutral = Color(hex: "#5A5A60")

    private var base: Color {
        if !enabled { return scheme == .dark ? Color(hex: "#3A3A3E") : Color(hex: "#D6D6DA") }
        if toggle && !active { return Self.neutral }
        return color.darkened(active ? 0.24 : 0.32)
    }

    private var fill: Color { (enabled && hover) ? base.lightened(0.12) : base }

    private var textColor: Color {
        if !enabled { return scheme == .dark ? Color(hex: "#9A9AA0") : Color(hex: "#6E6E73") }
        return .white
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(enabled && toggle && !active ? color : textColor)
                .symbolEffect(.pulse, isActive: spinning)
            if let title {
                Text(title).font(.system(size: 12, weight: .bold)).lineLimit(1)
                    .foregroundStyle(textColor)
            }
        }
        .padding(.horizontal, title == nil ? 9 : 12)
        .padding(.vertical, 7)
        .background(
            Capsule().fill(LinearGradient(colors: [fill.lightened(0.06), fill.darkened(0.06)],
                                          startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            Capsule().strokeBorder(active && enabled ? Color.white.opacity(0.9)
                                   : Color.black.opacity(enabled ? 0.25 : 0.12),
                                   lineWidth: active && enabled ? 1.5 : 1)
        )
        .shadow(color: enabled ? (active ? color.opacity(0.6) : .black.opacity(0.18)) : .clear,
                radius: active ? 7 : 1.5, y: active ? 0 : 1)
        .contentShape(Capsule())
        .animation(.easeOut(duration: 0.15), value: hover)
        .animation(.easeOut(duration: 0.2), value: active)
    }
}

extension Color {
    /// Mix with black by `amount` (0…1).
    func darkened(_ amount: CGFloat) -> Color { mixed(with: .black, amount) }
    /// Mix with white by `amount` (0…1).
    func lightened(_ amount: CGFloat) -> Color { mixed(with: .white, amount) }

    private func mixed(with other: NSColor, _ amount: CGFloat) -> Color {
        guard let c = NSColor(self).usingColorSpace(.sRGB),
              let m = c.blended(withFraction: amount, of: other) else { return self }
        return Color(nsColor: m)
    }
}

/// Pill that opens a small popover menu.
struct PillMenu<Content: View>: View {
    let title: String
    let symbol: String
    let color: Color
    @ViewBuilder let content: (_ close: @escaping () -> Void) -> Content

    @State private var open = false
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button { open.toggle() } label: {
            PillLabel(title: title, symbol: symbol, color: color, active: open, hover: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(title)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                content { open = false }
            }
            .padding(8)
            .frame(minWidth: 240)
        }
    }
}

/// Row inside a PillMenu popover.
struct MenuRow: View {
    let title: String
    let symbol: String
    let color: Color
    let action: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(color).frame(width: 18)
                Text(title)
                Spacer()
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(hover ? color.opacity(0.18) : .clear))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Small coloured capsule label.
struct Chip: View {
    let text: String
    let color: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            Text(text).font(.system(size: 11, weight: .semibold)).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 2)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.18)))
        .overlay(Capsule().strokeBorder(color.opacity(0.4), lineWidth: 0.8))
    }
}

/// "Buy me a Coffee" button: Ko-fi yellow pill that opens the IU6CWS tip page.
let kofiURL = URL(string: "https://ko-fi.com/iu6cws")!

struct CoffeeButton: View {
    @State private var hover = false

    var body: some View {
        Button { NSWorkspace.shared.open(kofiURL) } label: {
            HStack(spacing: 6) {
                Text("☕").font(.system(size: 13))
                Text("Buy me a Coffee").font(.system(size: 12, weight: .bold))
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color(hex: hover ? "#FFE94D" : "#FFDD00")))
            .shadow(color: Color(hex: "#FFDD00").opacity(hover ? 0.5 : 0), radius: 6)
            .offset(y: hover ? -1 : 0)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
        .help(L("act.coffee"))
    }
}
