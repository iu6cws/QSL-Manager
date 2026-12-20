import SwiftUI
import AppKit

/// Front of the QSL: the station illustration, cropped to the card size.
struct FrontView: View {
    let image: NSImage
    var body: some View {
        Image(nsImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: CardView.size.width, height: CardView.size.height)
            .clipped()
            .environment(\.colorScheme, .light)
    }
}

/// Back of the QSL in the style of the IU6CWS illustration:
/// parchment paper, dark-red serif callsign, handwritten "73 de", country flag, ink table.
struct VintageCardView: View {
    let design: CardDesign
    let toCall: String
    let toName: String
    let qsos: [QSO]
    let confirmed: Bool

    private let ink = Color(red: 0.17, green: 0.15, blue: 0.13)
    private let paper = Color(red: 0.95, green: 0.92, blue: 0.86)
    private var red: Color { design.accent }

    private func serif(_ size: CGFloat) -> Font { Font(slabFont(size) as CTFont) }
    private func script(_ size: CGFloat) -> Font { .custom("SnellRoundhand-Bold", size: size) }
    private func text(_ size: CGFloat) -> Font { .custom("Georgia", size: size) }
    private func mono(_ size: CGFloat) -> Font { .custom("Courier-Bold", size: size) }

    var body: some View {
        ZStack {
            paperBackground
            RoundedRectangle(cornerRadius: 12).strokeBorder(ink.opacity(0.85), lineWidth: 2).padding(8)
            RoundedRectangle(cornerRadius: 9).strokeBorder(ink.opacity(0.35), lineWidth: 0.8).padding(13)

            VStack(spacing: 6) {
                Text(design.header.uppercased())
                    .font(.system(size: 13, weight: .semibold)).tracking(4).foregroundStyle(ink)
                headerRow
                table
                Spacer(minLength: 0)
                bottomRow
                Text(design.tagline.uppercased())
                    .font(.system(size: 11, weight: .semibold)).tracking(3).foregroundStyle(ink)
            }
            .padding(.horizontal, 30)
            .padding(.top, 22)
            .padding(.bottom, 20)
        }
        .frame(width: CardView.size.width, height: CardView.size.height)
        .environment(\.colorScheme, .light)
    }

    // MARK: Paper

    private var paperBackground: some View {
        ZStack {
            // Opaque vignette (no transparent gradient stops: PDF printing turns those into a black disc).
            RadialGradient(colors: [paper, paper, Color(red: 0.88, green: 0.83, blue: 0.73)],
                           center: .center, startRadius: 0, endRadius: 470)
            if let bg = design.background {
                Image(nsImage: bg).resizable().scaledToFill()
                    .frame(width: CardView.size.width, height: CardView.size.height).clipped()
                    .grayscale(1)
                    .opacity(max(0.04, 1 - design.veil) * 0.6)
            }
            // pencil hatching (solid colour, multiplied: no alpha)
            Path { p in
                var x = -450.0
                while x < 700 {
                    p.move(to: CGPoint(x: x, y: 450))
                    p.addLine(to: CGPoint(x: x + 450, y: 0))
                    x += 7
                }
            }
            .stroke(Color(red: 0.965, green: 0.955, blue: 0.94), lineWidth: 0.8)
            .blendMode(.multiply)
        }
    }

    // MARK: Header

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: -4) {
                Text(design.myCall)
                    .font(serif(64)).foregroundStyle(red)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(design.footer)
                    .font(script(24)).foregroundStyle(ink)
                    .padding(.leading, 6)
            }
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                flag.padding(.bottom, 3)
                Text("QTH").font(text(12)).foregroundStyle(ink)
                Text(design.qthLine).font(text(13)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(design.locatorLine).font(text(10.5)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(design.zonesLine).font(text(10.5)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(width: 150)
            VStack(spacing: 1) {
                Text("TO RADIO").font(.system(size: 10, weight: .bold)).tracking(3).foregroundStyle(ink.opacity(0.8))
                Text(toCall).font(serif(28)).foregroundStyle(red).lineLimit(1).minimumScaleFactor(0.5)
                if !toName.isEmpty {
                    Text(toName).font(text(11)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(width: 160)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 6).fill(paper.opacity(0.9)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ink, lineWidth: 1.5))
        }
    }

    /// Flag of the operator's country (from the callsign, or chosen in the settings).
    @ViewBuilder private var flag: some View {
        if let code = design.flagCode {
            FlagView(code: code)
                .frame(width: 54, height: 34)
                .overlay(Rectangle().stroke(ink.opacity(0.4), lineWidth: 0.6))
                .rotationEffect(.degrees(-2))
        } else {
            Color.clear.frame(width: 54, height: 34)
        }
    }

    // MARK: Table

    private var table: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("CONFIRMING OUR QSO")
                .font(.system(size: 10.5, weight: .bold)).tracking(3).foregroundStyle(red)
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(["DATE", "UTC", "MHz", "BAND", "MODE", "RST R", "RST S"], id: \.self) { h in
                        Text(h).font(.system(size: 10.5, weight: .bold)).tracking(1)
                            .foregroundStyle(paper)
                            .frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                }
                .background(ink)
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
                    .background(paper.opacity(0.75))
                    .overlay(alignment: .bottom) { Rectangle().fill(ink.opacity(0.35)).frame(height: 0.6) }
                }
            }
            .overlay(Rectangle().strokeBorder(ink, lineWidth: 1.2))
        }
    }

    private func cell(_ s: String) -> some View {
        Text(s.isEmpty ? " " : s)
            .font(mono(12.5)).foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3.5)
    }

    // MARK: Bottom

    private var bottomRow: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(design.stationLine).font(text(10.5)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(design.antennaLine).font(text(10.5)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 14) {
                    check("PSE QSL", on: !confirmed)
                    check("TNX QSL", on: confirmed)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(design.slogan).font(script(22)).foregroundStyle(red)
                Rectangle().fill(red).frame(width: 170, height: 1.5).rotationEffect(.degrees(-2))
            }
        }
    }

    private func check(_ label: String, on: Bool) -> some View {
        HStack(spacing: 4) {
            ZStack {
                Rectangle().strokeBorder(ink, lineWidth: 1.2).frame(width: 12, height: 12)
                if on { Text("✓").font(.system(size: 13, weight: .heavy)).foregroundStyle(red).offset(x: 1, y: -2) }
            }
            Text(label).font(.system(size: 11, weight: .bold)).foregroundStyle(ink)
        }
    }
}
