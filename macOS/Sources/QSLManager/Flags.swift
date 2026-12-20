import SwiftUI

/// One primitive of a flag drawn in a 54x34 box. x,y are normalised to the box;
/// circle radius and line width are in units of the box height.
enum FlagShape {
    case rect(Double, Double, Double, Double, String)
    case circle(Double, Double, Double, String)
    case line(Double, Double, Double, Double, Double, String)
    case poly([Double], String)
}

/// Country flags chosen from the operator's callsign (ITU prefixes).
enum Flags {
    /// Portable/operating suffixes that are never a country prefix after the callsign.
    private static let suffixes: Set<String> = ["P", "M", "MM", "AM", "QRP", "A", "B", "LH", "R", "J"]

    /// Part of the callsign that carries the prefix ("EA8/IU6CWS" → "EA8", "IU6CWS/P" → "IU6CWS").
    static func prefixPart(_ call: String) -> String {
        let parts = call.uppercased().trimmingCharacters(in: .whitespaces).split(separator: "/", omittingEmptySubsequences: false)
        var best = ""
        for (i, sub) in parts.enumerated() {
            let p = String(sub)
            if p.isEmpty { continue }
            if i > 0 && (suffixes.contains(p) || (p.count == 1 && p.first!.isNumber)) { continue }
            if best.isEmpty || p.count < best.count { best = p }
        }
        return best
    }

    /// ISO country code for a callsign, nil if unknown.
    static func country(forCall call: String) -> String? {
        let p = prefixPart(call)
        var n = min(p.count, 4)
        while n > 0 {
            if let c = prefixes[String(p.prefix(n))] { return c }
            n -= 1
        }
        return nil
    }

    /// Flag to draw: setting "" = automatic, "none" = no flag, otherwise an ISO code.
    static func code(setting: String, call: String) -> String? {
        switch setting {
        case "", "auto": return country(forCall: call)
        case "none": return nil
        default: return shapes[setting] != nil ? setting : country(forCall: call)
        }
    }

    static func name(_ code: String) -> String {
        guard let c = countries.first(where: { $0.code == code }) else { return code }
        return L10n.lang == "en" ? c.en : c.it
    }

    /// Draws the flag into rect.
    static func draw(_ code: String, in rect: CGRect, context ctx: GraphicsContext) {
        guard let list = shapes[code] else { return }
        var c = ctx
        c.clip(to: Path(rect))
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        func pt(_ px: Double, _ py: Double) -> CGPoint { CGPoint(x: x + px * w, y: y + py * h) }
        for s in list {
            switch s {
            case let .rect(rx, ry, rw, rh, col):
                c.fill(Path(CGRect(x: x + rx * w - 0.15, y: y + ry * h - 0.15, width: rw * w + 0.3, height: rh * h + 0.3)),
                       with: .color(Color(hex: col)))
            case let .circle(cx, cy, r, col):
                let rr = r * h
                c.fill(Path(ellipseIn: CGRect(x: x + cx * w - rr, y: y + cy * h - rr, width: rr * 2, height: rr * 2)),
                       with: .color(Color(hex: col)))
            case let .line(x1, y1, x2, y2, lw, col):
                var p = Path()
                p.move(to: pt(x1, y1))
                p.addLine(to: pt(x2, y2))
                c.stroke(p, with: .color(Color(hex: col)), lineWidth: lw * h)
            case let .poly(v, col):
                var p = Path()
                var i = 0
                while i + 1 < v.count {
                    if i == 0 { p.move(to: pt(v[i], v[i + 1])) } else { p.addLine(to: pt(v[i], v[i + 1])) }
                    i += 2
                }
                p.closeSubpath()
                c.fill(p, with: .color(Color(hex: col)))
            }
        }
    }
}

/// A flag as a view (any size, drawn to fill it).
struct FlagView: View {
    let code: String
    var body: some View {
        Canvas { ctx, size in
            Flags.draw(code, in: CGRect(origin: .zero, size: size), context: ctx)
        }
    }
}
