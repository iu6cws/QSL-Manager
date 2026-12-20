import SwiftUI
import AppKit

// Card templates: "vintage" (classic: your illustration + parchment back),
// "dx" (night sky, globe and tower) and "xmas" (Christmas).
// Same layout and coordinates as the Windows renderer (windows/templates.go).

/// Deterministic random sequence (same numbers as the Windows version).
struct LCG {
    var s: UInt64
    mutating func next() -> Double {
        s = (s &* 1103515245 &+ 12345) % 2147483648
        return Double(s) / 2147483648
    }
}

enum CardFont: String {
    case slab = "Rockwell-ExtraBold"
    case script = "SnellRoundhand-Bold"
    case text = "Georgia"
    case mono = "Courier-Bold"
    case sansBold = "HelveticaNeue-Bold"
    case sansSemi = "HelveticaNeue-Medium"
}

/// Solid colour equal to `fg` with opacity `a` over `bg` (no transparency: safe for PDF printing).
func blend(_ fg: String, over bg: String, _ a: Double) -> Color {
    func rgb(_ h: String) -> (Double, Double, Double) {
        var s = h
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }
    let f = rgb(fg), b = rgb(bg)
    return Color(.sRGB, red: f.0 * a + b.0 * (1 - a), green: f.1 * a + b.1 * (1 - a), blue: f.2 * a + b.2 * (1 - a), opacity: 1)
}

/// Heavy slab font for callsigns: Rockwell when installed, otherwise a similar heavy face.
func slabFont(_ size: CGFloat) -> NSFont {
    for name in ["Rockwell-ExtraBold", "Rockwell-Bold", "AmericanTypewriter-Bold", "Georgia-Bold"] {
        if let f = NSFont(name: name, size: size) { return f }
    }
    return NSFont.systemFont(ofSize: size, weight: .black)
}

/// Small drawing helper over a Canvas context, in card design units (700x450).
struct Painter {
    let ctx: GraphicsContext

    enum Align { case left, center, right }

    func nsFont(_ f: CardFont, _ size: CGFloat) -> NSFont {
        if f == .slab { return slabFont(size) }
        return NSFont(name: f.rawValue, size: size) ?? NSFont.systemFont(ofSize: size, weight: .semibold)
    }

    func width(_ s: String, _ f: CardFont, _ size: CGFloat, tracking: CGFloat = 0) -> CGFloat {
        let w = (s as NSString).size(withAttributes: [.font: nsFont(f, size)]).width
        return w + tracking * CGFloat(max(0, s.count - 1))
    }

    /// Largest size ≤ size so that s fits in maxW.
    func fit(_ s: String, _ f: CardFont, _ size: CGFloat, _ maxW: CGFloat) -> CGFloat {
        var z = size
        while z > 6 && width(s, f, z) > maxW { z -= 0.5 }
        return z
    }

    /// Draws text with its baseline at y.
    func text(_ s: String, _ f: CardFont, _ size: CGFloat, _ color: Color, x: CGFloat, y: CGFloat,
              align: Align = .left, tracking: CGFloat = 0) {
        guard !s.isEmpty else { return }
        let font = nsFont(f, size)
        let resolved = ctx.resolve(Text(s).font(Font(font as CTFont)).tracking(tracking).foregroundColor(color))   // same font that was measured
        let w = width(s, f, size, tracking: tracking)
        let x0: CGFloat
        switch align {
        case .left: x0 = x
        case .center: x0 = x - w / 2
        case .right: x0 = x - w
        }
        ctx.draw(resolved, at: CGPoint(x: x0, y: y - font.ascender), anchor: .topLeading)
    }

    func fill(_ p: Path, _ c: Color) { ctx.fill(p, with: .color(c)) }
    func stroke(_ p: Path, _ c: Color, _ lw: CGFloat, round: Bool = false) {
        ctx.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: lw, lineCap: round ? .round : .butt, lineJoin: .round))
    }
    func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }
    func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }
    func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x1, y: y1))
        p.addLine(to: CGPoint(x: x2, y: y2))
        return p
    }
    func poly(_ pts: [CGPoint]) -> Path {
        var p = Path()
        if let f = pts.first { p.move(to: f) }
        for q in pts.dropFirst() { p.addLine(to: q) }
        p.closeSubpath()
        return p
    }
    /// Arc as a polyline; angles in degrees, y pointing down (like the Windows renderer).
    func arc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, from a0: Double, to a1: Double) -> Path {
        var p = Path()
        let steps = 40
        for i in 0...steps {
            let a = (a0 + (a1 - a0) * Double(i) / Double(steps)) * .pi / 180
            let q = CGPoint(x: cx + r * cos(a), y: cy + r * sin(a))
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        return p
    }

    func snowflake(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ c: Color) {
        var p = Path()
        for k in 0..<6 {
            let a = Double(k) * .pi / 3
            let dx = cos(a) * size, dy = sin(a) * size
            p.move(to: CGPoint(x: x - dx, y: y - dy))
            p.addLine(to: CGPoint(x: x + dx, y: y + dy))
            let bx = x + dx * 0.55, by = y + dy * 0.55
            for s in [-1.0, 1.0] {
                let b = a + s * .pi / 4
                p.move(to: CGPoint(x: bx, y: by))
                p.addLine(to: CGPoint(x: bx + cos(b) * size * 0.35, y: by + sin(b) * size * 0.35))
            }
        }
        stroke(p, c, size / 6, round: true)
    }

    func star(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ c: Color) {
        var pts: [CGPoint] = []
        for i in 0..<10 {
            let rr = i % 2 == 1 ? r * 0.42 : r
            let a = -Double.pi / 2 + Double(i) * .pi / 5
            pts.append(CGPoint(x: cx + rr * cos(a), y: cy + rr * sin(a)))
        }
        fill(poly(pts), c)
    }

    func flag(_ code: String?, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, border: Color? = nil) {
        guard let code else { return }
        Flags.draw(code, in: CGRect(x: x, y: y, width: w, height: h), context: ctx)
        if let border { stroke(Path(CGRect(x: x, y: y, width: w, height: h)), border, 0.6) }
    }
}

// MARK: - Themes for the back

struct CardTheme {
    let paper, ink, band, bandText, call, toCall, accent, row1, row2, border1, border2: String
    let script: (CardDesign) -> String
    let decorate: (Painter) -> Void

    static let all: [String: CardTheme] = [
        "dx": CardTheme(paper: "#F3F6FA", ink: "#18222E", band: "#0F2747", bandText: "#CFE3F7", call: "#FFFFFF",
                        toCall: "#0F2747", accent: "#1F5FA8", row1: "#FFFFFF", row2: "#E6EEF7",
                        border1: "#0F2747", border2: "#6FA8DC",
                        script: { $0.slogan }, decorate: CardTheme.decorateDX),
        "xmas": CardTheme(paper: "#FBF7EE", ink: "#2A2320", band: "", bandText: "#2A2320", call: "#B3122E",
                          toCall: "#B3122E", accent: "#1E6B3A", row1: "#FFFFFF", row2: "#EEF5EF",
                          border1: "#B3122E", border2: "#1E6B3A",
                          script: { _ in "Merry Christmas & 73" }, decorate: CardTheme.decorateXmas),
    ]

    private static func wave(_ p: Painter, y0: CGFloat, k: Int, amp: CGFloat, period: CGFloat, step: CGFloat,
                             from x0: CGFloat, to x1: CGFloat) -> Path {
        var path = Path()
        var x = x0
        while x <= x1 {
            let y = y0 + amp * CGFloat(sin(Double(x / period) + Double(k)))
            if x == x0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            x += step
        }
        return path
    }

    static func decorateDX(_ p: Painter) {
        for k in 0..<3 {
            p.stroke(wave(p, y0: 128 + CGFloat(k) * 7, k: k, amp: 5, period: 34, step: 3, from: 22, to: 678),
                     blend("#4FC3F7", over: "#0F2747", 0.22 - Double(k) * 0.05), 1.2)
        }
        for k in 0..<4 {
            p.stroke(wave(p, y0: 380 + CGFloat(k) * 8, k: k, amp: 6, period: 40, step: 4, from: 20, to: 680),
                     blend("#1F5FA8", over: "#F3F6FA", 0.10), 1.2)
        }
    }

    static func decorateXmas(_ p: Painter) {
        var r = LCG(s: 7)
        for _ in 0..<40 {
            let x = CGFloat(20 + r.next() * 660), y = CGFloat(20 + r.next() * 410), sz = CGFloat(4 + r.next() * 6)
            if y > 150 && y < 300 { continue }   // keep the QSO table clean
            p.snowflake(x, y, sz, blend("#7FA7C9", over: "#FBF7EE", 0.13))
        }
        holly(p, 668, 32, 1)
        holly(p, 32, 418, -1)
    }

    static func hollyLeaf(_ x: CGFloat, _ y: CGFloat, _ a: Double, _ l: CGFloat) -> [CGPoint] {
        var pts: [(CGFloat, CGFloat)] = []
        let n = 6
        func w(_ i: Int) -> CGFloat {
            var v = CGFloat(sin(Double(i) / Double(n) * .pi)) * l * 0.28
            if i % 2 == 1 { v *= 1.35 }
            return v
        }
        for i in 0...n { pts.append((CGFloat(i) / CGFloat(n) * l, -w(i))) }
        for i in stride(from: n - 1, to: 0, by: -1) { pts.append((CGFloat(i) / CGFloat(n) * l, w(i))) }
        let ca = CGFloat(cos(a)), sa = CGFloat(sin(a))
        return pts.map { CGPoint(x: x + $0.0 * ca - $0.1 * sa, y: y + $0.0 * sa + $0.1 * ca) }
    }

    static func holly(_ p: Painter, _ x: CGFloat, _ y: CGFloat, _ dir: CGFloat) {
        for (i, deg) in [200.0, 250.0].enumerated() {
            var ang = deg * .pi / 180
            if dir < 0 { ang += .pi }
            p.fill(p.poly(hollyLeaf(x, y, ang, 38)), Color(hex: i == 0 ? "#1E6B3A" : "#2E8B4E"))
        }
        for o in [(0.0, 0.0), (-7.0, 4.0), (-2.0, 9.0)] {
            let bx = x + CGFloat(o.0) * dir, by = y + CGFloat(o.1) * dir
            p.fill(p.circle(bx, by, 5), Color(hex: "#C8102E"))
            p.fill(p.circle(bx - 1.5, by - 1.5, 1.3), blend("#FFFFFF", over: "#C8102E", 0.6))
        }
    }
}

/// Back of the QSL for the dx / xmas templates.
struct ThemedCardView: View {
    let design: CardDesign
    let theme: CardTheme
    let toCall: String
    let toName: String
    let qsos: [QSO]
    let confirmed: Bool

    var body: some View {
        Canvas { ctx, _ in draw(Painter(ctx: ctx)) }
            .frame(width: CardView.size.width, height: CardView.size.height)
            .environment(\.colorScheme, .light)
    }

    private func draw(_ p: Painter) {
        let th = theme, d = design
        let ink = Color(hex: th.ink), acc = Color(hex: th.accent), bandText = Color(hex: th.bandText)
        p.fill(Path(CGRect(x: 0, y: 0, width: 700, height: 450)), Color(hex: th.paper))
        if !th.band.isEmpty { p.fill(p.rr(20, 20, 660, 132, 8), Color(hex: th.band)) }
        th.decorate(p)
        p.stroke(p.rr(9, 9, 682, 432, 12), Color(hex: th.border1), 3)
        p.stroke(p.rr(14.5, 14.5, 671, 421, 9), Color(hex: th.border2), 1)

        p.text(d.header.uppercased(), .sansSemi, 11, bandText, x: 350, y: 40, align: .center, tracking: 4)
        p.text(d.myCall, .slab, p.fit(d.myCall, .slab, 60, 320), Color(hex: th.call), x: 36, y: 104)
        p.text(d.footer, .script, p.fit(d.footer, .script, 26, 320), bandText, x: 44, y: 138)

        // flag + QTH
        let qcx: CGFloat = 421
        p.flag(d.flagCode, qcx - 27, 46, 54, 34, border: Color(hex: "#555555"))
        p.text(d.qthLine, .text, p.fit(d.qthLine, .text, 13, 150), bandText, x: qcx, y: 100, align: .center)
        p.text(d.locatorLine, .text, p.fit(d.locatorLine, .text, 10.5, 150), bandText, x: qcx, y: 116, align: .center)
        p.text(d.zonesLine, .text, p.fit(d.zonesLine, .text, 10.5, 150), bandText, x: qcx, y: 130, align: .center)

        // TO RADIO
        let bx: CGFloat = 510, by: CGFloat = 40, bw: CGFloat = 160, bh: CGFloat = 96
        p.fill(p.rr(bx, by, bw, bh, 8), Color(hex: th.row1))
        p.stroke(p.rr(bx, by, bw, bh, 8), acc, 1.5)
        p.text("TO RADIO", .sansBold, 10, ink, x: bx + bw / 2, y: by + 20, align: .center, tracking: 3)
        p.text(toCall, .slab, p.fit(toCall, .slab, 28, bw - 16), Color(hex: th.toCall), x: bx + bw / 2, y: by + 56, align: .center)
        p.text(toName, .text, p.fit(toName, .text, 11, bw - 14), ink, x: bx + bw / 2, y: by + 78, align: .center)

        // table
        p.text("CONFIRMING OUR QSO", .sansBold, 10.5, acc, x: 30, y: 174, tracking: 3)
        let tx: CGFloat = 30, ty: CGFloat = 180, tw: CGFloat = 640
        let colW = tw / 7, hdrH: CGFloat = 20, rowH: CGFloat = 22
        p.fill(Path(CGRect(x: tx, y: ty, width: tw, height: hdrH)), acc)
        for (i, h) in ["DATE", "UTC", "MHz", "BAND", "MODE", "RST R", "RST S"].enumerated() {
            p.text(h, .sansBold, 10.5, .white, x: tx + colW * CGFloat(i) + colW / 2, y: ty + 14.5, align: .center, tracking: 1)
        }
        for r in 0..<4 {
            let y = ty + hdrH + CGFloat(r) * rowH
            p.fill(Path(CGRect(x: tx, y: y, width: tw, height: rowH)), Color(hex: r % 2 == 0 ? th.row1 : th.row2))
            if r < qsos.count {
                let q = qsos[r]
                for (i, v) in [q.cardDate, q.displayTime, q.freqMHz, q.band, q.mode, q.rstRcvd, q.rstSent].enumerated() {
                    p.text(v, .mono, 12.5, ink, x: tx + colW * CGFloat(i) + colW / 2, y: y + 15.5, align: .center)
                }
            }
        }
        p.stroke(Path(CGRect(x: tx, y: ty, width: tw, height: hdrH + 4 * rowH)), acc, 1.2)

        // bottom
        p.text(d.stationLine, .text, p.fit(d.stationLine, .text, 10.5, 400), ink, x: 30, y: 312)
        p.text(d.antennaLine, .text, p.fit(d.antennaLine, .text, 10.5, 400), ink, x: 30, y: 327)
        let tick = th.call == "#FFFFFF" ? acc : Color(hex: th.call)
        func check(_ x: CGFloat, _ label: String, _ on: Bool) {
            p.stroke(Path(CGRect(x: x, y: 337, width: 12, height: 12)), ink, 1.2)
            if on {
                var m = Path()
                m.move(to: CGPoint(x: x + 2, y: 343))
                m.addLine(to: CGPoint(x: x + 5.5, y: 347))
                m.addLine(to: CGPoint(x: x + 13, y: 334))
                p.stroke(m, tick, 2.2)
            }
            p.text(label, .sansBold, 11, ink, x: x + 17, y: 347.5)
        }
        check(30, "PSE QSL", !confirmed)
        check(118, "TNX QSL", confirmed)

        let script = th.script(d)
        p.text(script, .script, p.fit(script, .script, 28, 300), Color(hex: th.toCall), x: 670, y: 345, align: .right)
        p.text(d.tagline.uppercased(), .sansSemi, 11, ink, x: 350, y: 418, align: .center, tracking: 3)
    }
}

// MARK: - Fronts

struct DXFrontView: View {
    let design: CardDesign

    var body: some View {
        Canvas { ctx, _ in draw(Painter(ctx: ctx)) }
            .frame(width: CardView.size.width, height: CardView.size.height)
            .environment(\.colorScheme, .light)
    }

    private func draw(_ p: Painter) {
        let d = design
        p.ctx.fill(Path(CGRect(x: 0, y: 0, width: 700, height: 450)),
                   with: .linearGradient(Gradient(colors: [Color(hex: "#071327"), Color(hex: "#1B4677")]),
                                         startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: 450)))
        var r = LCG(s: 42)
        for _ in 0..<110 {
            let x = CGFloat(r.next() * 700), y = CGFloat(r.next() * 330), rad = CGFloat(0.5 + r.next() * 1.2), a = 0.3 + r.next() * 0.6
            p.fill(p.circle(x, y, rad), Color.white.opacity(a))
        }

        // globe
        let gx: CGFloat = 548, gy: CGFloat = 258, gr: CGFloat = 148
        let globe = p.circle(gx, gy, gr)
        p.ctx.fill(globe, with: .radialGradient(Gradient(colors: [Color(hex: "#1D4E86"), Color(hex: "#0B2547")]),
                                                center: CGPoint(x: gx - 50, y: gy - 60), startRadius: 10, endRadius: gr + 60))
        var gc = p.ctx
        gc.clip(to: globe)
        let gp = Painter(ctx: gc)
        let grid = Color(hex: "#5FB3F0").opacity(0.35)
        for k in 1...5 {
            let rx = gr * CGFloat(cos(Double(k) * .pi / 12))
            gp.stroke(Path(ellipseIn: CGRect(x: gx - rx, y: gy - gr, width: rx * 2, height: gr * 2)), grid, 1)
        }
        gp.stroke(gp.line(gx, gy - gr, gx, gy + gr), grid, 1)
        for k in -4...4 {
            let y = gy + CGFloat(k) * gr / 5
            gp.stroke(gp.line(gx - gr, y, gx + gr, y), grid, 1)
        }
        p.stroke(globe, Color(hex: "#5FB3F0").opacity(0.7), 2)

        // ground
        var ground = Path()
        ground.move(to: CGPoint(x: 0, y: 450))
        var x: CGFloat = 0
        while x <= 700 {
            let s1: Double = sin(Double(x) / 70), s2: Double = sin(Double(x) / 23)
            ground.addLine(to: CGPoint(x: x, y: 408 + 8 * CGFloat(s1) + 3 * CGFloat(s2)))
            x += 5
        }
        ground.addLine(to: CGPoint(x: 700, y: 450))
        ground.closeSubpath()
        p.fill(ground, Color(hex: "#050C18"))

        // lattice tower with yagi
        let tc = Color(hex: "#DDE7F2")
        let topY: CGFloat = 128, baseY: CGFloat = 412
        func lx(_ y: CGFloat) -> CGFloat { gx - 7 - (y - topY) / (baseY - topY) * 18 }
        func rx(_ y: CGFloat) -> CGFloat { gx + 7 + (y - topY) / (baseY - topY) * 18 }
        p.stroke(p.line(lx(topY), topY, lx(baseY), baseY), tc, 1.8)
        p.stroke(p.line(rx(topY), topY, rx(baseY), baseY), tc, 1.8)
        var y = topY
        while y < baseY - 1 {
            p.stroke(p.line(lx(y), y, rx(y + 21), y + 21), tc, 1)
            p.stroke(p.line(rx(y), y, lx(y + 21), y + 21), tc, 1)
            y += 21
        }
        p.stroke(p.line(gx, topY, gx, topY - 22), tc, 2)
        p.stroke(p.line(gx - 50, topY - 14, gx + 50, topY - 14), tc, 2)
        let elements: [(CGFloat, CGFloat)] = [(-46, 15), (-26, 13), (-6, 12), (14, 11), (34, 10), (48, 9)]
        for e in elements {
            let ex = gx + e.0, y0 = topY - 14 - e.1, y1 = topY - 14 + e.1
            p.stroke(p.line(ex, y0, ex, y1), tc, 2)
        }
        let radii: [CGFloat] = [30, 52, 74]
        for (k, rr) in radii.enumerated() {
            let c = Color(hex: "#4FC3F7").opacity(0.9 - Double(k) * 0.25)
            p.stroke(p.arc(gx, topY - 22, rr, from: 205, to: 335), c, 2.5)
        }

        // texts
        let cyan = Color(hex: "#4FC3F7")
        p.stroke(p.rr(40, 92, 64, 28, 6), cyan, 1.5)
        p.text("QSL", .sansBold, 16, cyan, x: 72, y: 112, align: .center)
        p.flag(d.flagCode, 116, 93, 42, 26)
        p.text(d.myCall, .slab, p.fit(d.myCall, .slab, 92, 340), .white, x: 38, y: 205)
        p.text(d.qthLine, .text, p.fit(d.qthLine, .text, 20, 330), Color(hex: "#CFE3F7"), x: 42, y: 238)
        p.text(d.locatorLine, .text, p.fit(d.locatorLine, .text, 15, 330), Color(hex: "#8FB8E0"), x: 42, y: 260)
        p.text(d.tagline.uppercased(), .sansSemi, 11, Color(hex: "#8FB8E0"), x: 42, y: 300, tracking: 3)
        p.stroke(p.rr(10, 10, 680, 430, 12), cyan.opacity(0.5), 1.5)
    }
}

struct XmasFrontView: View {
    let design: CardDesign

    var body: some View {
        Canvas { ctx, _ in draw(Painter(ctx: ctx)) }
            .frame(width: CardView.size.width, height: CardView.size.height)
            .environment(\.colorScheme, .light)
    }

    private func draw(_ p: Painter) {
        let d = design
        p.ctx.fill(Path(CGRect(x: 0, y: 0, width: 700, height: 450)),
                   with: .radialGradient(Gradient(colors: [Color(hex: "#17603F"), Color(hex: "#08241A")]),
                                         center: CGPoint(x: 300, y: 200), startRadius: 20, endRadius: 480))
        var r = LCG(s: 2025)
        for _ in 0..<140 {
            let x = CGFloat(r.next() * 700), y = CGFloat(r.next() * 420), rad = CGFloat(0.8 + r.next() * 1.8), a = 0.35 + r.next() * 0.55
            p.fill(p.circle(x, y, rad), Color.white.opacity(a))
        }
        let flakes: [(CGFloat, CGFloat, CGFloat)] = [(60, 40, 9), (300, 60, 7), (400, 30, 6), (660, 70, 8), (380, 250, 6), (660, 300, 7), (250, 380, 7)]
        for f in flakes {
            p.snowflake(f.0, f.1, f.2, Color.white.opacity(0.55))
        }

        // snowy ground
        func hill(_ off: Double, _ c: Color) {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: 450))
            var x = 0.0
            while x <= 700 {
                let yy: Double = 400 + off + sin(x / 95 + off) * 12
                path.addLine(to: CGPoint(x: x, y: yy))
                x += 5
            }
            path.addLine(to: CGPoint(x: 700, y: 450))
            path.closeSubpath()
            p.fill(path, c)
        }
        hill(-8, Color(hex: "#C9DCE8"))
        hill(4, Color(hex: "#F4F8FB"))

        // tree
        let tx: CGFloat = 545
        let tiers: [(CGFloat, CGFloat, CGFloat)] = [(95, 210, 70), (150, 290, 95), (225, 378, 122)]
        p.fill(Path(CGRect(x: tx - 12, y: 372, width: 24, height: 34)), Color(hex: "#6B3E1F"))
        for t in tiers.reversed() {
            p.fill(p.poly([CGPoint(x: tx, y: t.0), CGPoint(x: tx + t.2, y: t.1), CGPoint(x: tx - t.2, y: t.1)]), Color(hex: "#1F8A4C"))
            p.fill(p.poly([CGPoint(x: tx, y: t.0), CGPoint(x: tx + t.2, y: t.1), CGPoint(x: tx, y: t.1)]), Color(hex: "#17703D"))
            p.stroke(p.line(tx - t.2 + 4, t.1 - 1, tx + t.2 - 4, t.1 - 1), Color.white.opacity(0.85), 3)
        }
        let garlands: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(tx - 40, 160, tx + 45, 195), (tx - 70, 235, tx + 70, 275), (tx - 95, 305, tx + 100, 355)]
        for g in garlands {
            var path = Path()
            let cx: CGFloat = (g.0 + g.2) / 2
            let cy: CGFloat = (g.1 + g.3) / 2 + 14
            path.move(to: CGPoint(x: g.0, y: g.1))
            path.addQuadCurve(to: CGPoint(x: g.2, y: g.3), control: CGPoint(x: cx, y: cy))
            p.stroke(path, Color(hex: "#F2C14E").opacity(0.9), 2)
        }
        let balls = ["#D7263D", "#F2C14E", "#4FA3E0"]
        let ornaments: [(CGFloat, CGFloat, Int)] = [(tx - 25, 185, 0), (tx + 30, 200, 1), (tx, 170, 2), (tx - 55, 262, 1), (tx + 50, 250, 0),
                  (tx + 10, 280, 2), (tx - 80, 345, 2), (tx - 30, 330, 0), (tx + 40, 345, 1), (tx + 85, 362, 0), (tx - 5, 360, 1)]
        for o in ornaments {
            p.fill(p.circle(o.0, o.1, 6.5), Color(hex: balls[o.2]))
            p.fill(p.circle(o.0 - 2, o.1 - 2, 1.8), Color.white.opacity(0.6))
        }
        p.star(tx, 92, 22, Color(hex: "#F2C14E"))

        // gifts
        func gift(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ box: String, _ ribbon: String) {
            let rb = Color(hex: ribbon)
            p.fill(Path(CGRect(x: x, y: y, width: w, height: h)), Color(hex: box))
            p.fill(Path(CGRect(x: x + w / 2 - 3, y: y, width: 6, height: h)), rb)
            p.fill(Path(CGRect(x: x, y: y + h / 2 - 3, width: w, height: 6)), rb)
            p.fill(Path(ellipseIn: CGRect(x: x + w / 2 - 13, y: y - 8, width: 14, height: 8)), rb)
            p.fill(Path(ellipseIn: CGRect(x: x + w / 2 - 1, y: y - 8, width: 14, height: 8)), rb)
        }
        gift(450, 380, 44, 32, "#C8102E", "#F2C14E")
        gift(604, 386, 38, 26, "#2B6CB0", "#F4F8FB")

        // texts
        let gold = Color(hex: "#F2C14E")
        p.text("Merry Christmas", .script, p.fit("Merry Christmas", .script, 60, 390), gold, x: 36, y: 128)
        p.text("& Happy New Year", .script, p.fit("& Happy New Year", .script, 34, 330), Color(hex: "#F4F8FB"), x: 90, y: 172)
        p.text(d.myCall, .slab, p.fit(d.myCall, .slab, 78, 360), .white, x: 38, y: 262)
        p.text(d.qthLine, .text, p.fit(d.qthLine, .text, 18, 360), Color(hex: "#DCE8F0"), x: 42, y: 292)
        p.text("73 & SEASON'S GREETINGS", .sansSemi, 11, gold, x: 42, y: 322, tracking: 3)
        p.flag(d.flagCode, 42, 338, 42, 26)

        p.stroke(p.rr(10, 10, 680, 430, 12), gold, 2)
        p.stroke(p.rr(15.5, 15.5, 669, 419, 9), Color(hex: "#D7263D"), 1)
    }
}

/// Renders (and caches) the front of the dx / xmas templates as an image.
@MainActor
enum TemplateFront {
    private static var cache: [String: NSImage] = [:]

    static func image(for d: CardDesign) -> NSImage? {
        let key = [d.style, d.myCall, d.qthLine, d.locatorLine, d.tagline, d.flagCode ?? "-"].joined(separator: "|")
        if let i = cache[key] { return i }
        let content: AnyView
        switch d.style {
        case "dx": content = AnyView(DXFrontView(design: d))
        case "xmas": content = AnyView(XmasFrontView(design: d))
        default: return nil
        }
        let r = ImageRenderer(content: content)
        r.scale = 2
        guard let cg = r.cgImage else { return nil }
        let img = NSImage(cgImage: cg, size: CardView.size)
        cache = [key: img]   // keep only the latest
        return img
    }
}
