import SwiftUI
import AppKit
import PDFKit

/// Snapshot of the card design (so rendering does not depend on observable objects).
struct CardDesign {
    var myCall: String
    var opName: String
    var qthLine: String
    var locatorLine: String
    var zonesLine: String
    var stationLine: String
    var antennaLine: String
    var footer: String
    var accent: Color
    var background: NSImage?
    var veil: Double
    var photo: NSImage?
    var vintage: Bool = true
    var front: NSImage?
    var header: String = ""
    var slogan: String = ""
    var tagline: String = ""
    var style: String = "vintage"      // "vintage" | "modern" | "dx" | "xmas"
    var flagCode: String? = nil

    private static var imageCache: [String: NSImage] = [:]
    private static func image(_ path: String) -> NSImage? {
        guard !path.isEmpty else { return nil }
        if let i = imageCache[path] { return i }
        let i = NSImage(contentsOfFile: path)
        if let i { imageCache[path] = i }
        return i
    }

    @MainActor
    static func from(_ s: AppSettings) -> CardDesign {
        var d = CardDesign(myCall: s.myCall, opName: s.opName, qthLine: s.qthLine, locatorLine: s.locatorLine,
                   zonesLine: s.zonesLine, stationLine: s.stationLine, antennaLine: s.antennaLine,
                   footer: s.footer, accent: Color(hex: s.accentHex), background: image(s.bgImagePath),
                   veil: s.bgVeil, photo: image(s.photoPath),
                   vintage: s.cardStyle != "modern", front: image(s.frontImagePath),
                   header: s.headerLine, slogan: s.slogan, tagline: s.tagline)
        d.style = s.cardStyle
        d.flagCode = Flags.code(setting: s.flagCountry, call: s.myCall)
        if let front = TemplateFront.image(for: d) { d.front = front }   // dx / xmas draw their own front
        return d
    }
}

struct CardView: View {
    static let size = CGSize(width: 700, height: 450)

    let design: CardDesign
    let toCall: String
    let toName: String
    let qsos: [QSO]
    let confirmed: Bool

    private let ink = Color(red: 0.10, green: 0.11, blue: 0.13)

    var body: some View {
        if let theme = CardTheme.all[design.style] {
            ThemedCardView(design: design, theme: theme, toCall: toCall, toName: toName, qsos: qsos, confirmed: confirmed)
        } else if design.vintage {
            VintageCardView(design: design, toCall: toCall, toName: toName, qsos: qsos, confirmed: confirmed)
        } else {
            modernBody
        }
    }

    private var modernBody: some View {
        ZStack {
            background
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(design.accent, lineWidth: 3)
                .padding(8)

            VStack(alignment: .leading, spacing: 12) {
                header
                qsoTable
                Spacer(minLength: 0)
                bottom
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 24)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private var background: some View {
        if let bg = design.background {
            ZStack {
                Image(nsImage: bg).resizable().scaledToFill()
                    .frame(width: Self.size.width, height: Self.size.height).clipped()
                Color.white.opacity(design.veil)
            }
        } else {
            ZStack {
                Color.white
                LinearGradient(colors: [design.accent.opacity(0.22), .white, design.accent.opacity(0.10)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                // Decorative waves
                Path { p in
                    for k in 0..<5 {
                        let y = 300.0 + Double(k) * 14
                        p.move(to: CGPoint(x: 0, y: y))
                        var x = 0.0
                        while x <= 700 {
                            p.addLine(to: CGPoint(x: x, y: y + sin(x / 38 + Double(k)) * 9))
                            x += 6
                        }
                    }
                }
                .stroke(design.accent.opacity(0.10), lineWidth: 2)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(design.myCall)
                    .font(.system(size: 66, weight: .black, design: .rounded))
                    .foregroundStyle(design.accent)
                    .shadow(color: .white.opacity(0.8), radius: 1)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(design.opName).font(.system(size: 20, weight: .semibold)).foregroundStyle(ink)
                Text(design.qthLine).font(.system(size: 14)).foregroundStyle(ink)
                Text(design.locatorLine).font(.system(size: 12)).foregroundStyle(ink.opacity(0.85))
                Text(design.zonesLine).font(.system(size: 12)).foregroundStyle(ink.opacity(0.85))
            }
            Spacer(minLength: 0)
            if let photo = design.photo {
                Image(nsImage: photo).resizable().scaledToFill()
                    .frame(width: 150, height: 112).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(design.accent, lineWidth: 2))
            }
            VStack(spacing: 2) {
                Text("TO RADIO").font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(ink.opacity(0.7))
                Text(toCall)
                    .font(.system(size: 30, weight: .heavy, design: .monospaced))
                    .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.5)
                if !toName.isEmpty {
                    Text(toName).font(.system(size: 11)).foregroundStyle(ink.opacity(0.8)).lineLimit(1)
                }
            }
            .frame(width: 170)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.88)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(design.accent, lineWidth: 2))
        }
    }

    private var qsoTable: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("CONFIRMING OUR QSO")
                .font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(design.accent)
            Grid(alignment: .center, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(["DATE", "UTC", "MHz", "BAND", "MODE", "RST R", "RST S"], id: \.self) { h in
                        Text(h).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                }
                .background(design.accent)
                ForEach(0..<4, id: \.self) { i in
                    let q: QSO? = i < qsos.count ? qsos[i] : nil
                    GridRow {
                        cell(q?.cardDate ?? "")
                        cell(q?.displayTime ?? "")
                        cell(q?.freqMHz ?? "")
                        cell(q?.band ?? "")
                        cell(q?.mode ?? "")
                        cell(q?.rstRcvd ?? "")
                        cell(q?.rstSent ?? "")
                    }
                    .background(i % 2 == 0 ? Color.white.opacity(0.92) : Color.white.opacity(0.75))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(design.accent.opacity(0.6), lineWidth: 1))
        }
    }

    private func cell(_ s: String) -> some View {
        Text(s.isEmpty ? " " : s)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }

    private var bottom: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(design.stationLine).font(.system(size: 11)).foregroundStyle(ink)
                Text(design.antennaLine).font(.system(size: 11)).foregroundStyle(ink)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 14) {
                    check("PSE QSL", on: !confirmed)
                    check("TNX QSL", on: confirmed)
                }
                Text(design.footer)
                    .font(.system(size: 20, weight: .semibold, design: .serif)).italic()
                    .foregroundStyle(design.accent)
            }
        }
    }

    private func check(_ label: String, on: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: on ? "checkmark.square.fill" : "square")
                .font(.system(size: 13)).foregroundStyle(design.accent)
            Text(label).font(.system(size: 12, weight: .bold)).foregroundStyle(ink)
        }
    }
}

// MARK: - Rendering

@MainActor
enum CardRenderer {
    static func view(design: CardDesign, qsos: [QSO], toName: String) -> CardView {
        CardView(design: design, toCall: qsos.first?.call ?? "", toName: toName, qsos: qsos,
                 confirmed: qsos.contains { $0.confirmed })
    }

    static func jpeg(design: CardDesign, qsos: [QSO], toName: String) -> Data? {
        let r = ImageRenderer(content: view(design: design, qsos: qsos, toName: toName))
        r.scale = 2
        guard let cg = r.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.9])
    }

    /// Front illustration as JPEG (original resolution).
    static func frontJPEG(design: CardDesign) -> Data? {
        guard let img = design.front, let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.92])
    }

    enum Layout { case a4, card }

    /// cards: each element is a list of up to 4 QSOs with the same station, plus the name to print.
    /// With a front image, every sheet of backs is preceded by a sheet of fronts in the same positions
    /// (print double-sided, flip on the short edge for A4).
    static func pdf(design: CardDesign, cards: [(qsos: [QSO], name: String)], layout: Layout) -> Data {
        let mm = 72.0 / 25.4
        let cardW = 140 * mm, cardH = 90 * mm
        // A4 landscape with 4 cards (2x2); one 140x90 mm card per page otherwise.
        let pageSize = layout == .a4 ? CGSize(width: 841.89, height: 595.28) : CGSize(width: cardW, height: cardH)
        let perPage = layout == .a4 ? 4 : 1
        let gapX = 6 * mm, gapY = 8 * mm
        let scale = cardW / CardView.size.width

        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: pageSize)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }

        /// Slot position; `mirror` swaps the columns for the backs page, so that with double-sided
        /// printing (flip on the short edge) every back lands behind its front.
        func origin(_ slot: Int, mirror: Bool = false) -> CGPoint {
            guard layout == .a4 else { return .zero }
            let marginX = (pageSize.width - 2 * cardW - gapX) / 2
            let marginY = (pageSize.height - 2 * cardH - gapY) / 2
            var col = slot % 2
            let row = slot / 2
            if mirror { col = 1 - col }
            let x = marginX + Double(col) * (cardW + gapX)
            let y = pageSize.height - marginY - cardH - Double(row) * (cardH + gapY)   // PDF origin is bottom-left
            return CGPoint(x: x, y: y)
        }

        func draw<V: View>(_ content: V, at o: CGPoint) {
            let r = ImageRenderer(content: content)
            r.render { _, render in
                ctx.saveGState()
                ctx.translateBy(x: o.x, y: o.y)
                ctx.scaleBy(x: scale, y: scale)
                render(ctx)
                ctx.restoreGState()
            }
            if layout == .a4 {
                ctx.saveGState()
                ctx.setStrokeColor(NSColor.lightGray.cgColor)
                ctx.setLineWidth(0.3)
                ctx.setLineDash(phase: 0, lengths: [3, 3])
                ctx.stroke(CGRect(x: o.x, y: o.y, width: cardW, height: cardH))
                ctx.restoreGState()
            }
        }

        var index = 0
        while index < cards.count {
            let batch = Array(cards[index..<min(index + perPage, cards.count)])
            if let front = design.front {
                ctx.beginPDFPage(nil)
                for slot in 0..<batch.count { draw(FrontView(image: front), at: origin(slot)) }
                ctx.endPDFPage()
            }
            ctx.beginPDFPage(nil)
            for (slot, card) in batch.enumerated() {
                draw(view(design: design, qsos: card.qsos, toName: card.name), at: origin(slot, mirror: design.front != nil))
            }
            ctx.endPDFPage()
            index += perPage
        }
        ctx.closePDF()
        return data as Data
    }

    @discardableResult
    static func printPDF(_ data: Data, title: String) -> Bool {
        guard let doc = PDFDocument(data: data) else { return false }
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        info.horizontalPagination = .clip
        info.verticalPagination = .clip
        guard let op = doc.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: true) else { return false }
        op.jobTitle = title
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        return op.run()
    }
}
