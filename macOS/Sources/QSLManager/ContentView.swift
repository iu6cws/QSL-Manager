import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: AppSettings

    @State private var filter: Filter = .pending
    @State private var selection = Set<QSO.ID>()
    @State private var search = ""
    @State private var confirmSend = false
    @State private var showFront = false

    private var rows: [QSO] { store.list(filter, search: search) }
    private var selectedQSOs: [QSO] { store.qsos.filter { selection.contains($0.id) } }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 240)
        } detail: {
            VStack(spacing: 0) {
                UpdateBanner()
                actionBar
                Divider()
                HSplitView {
                    VStack(spacing: 0) {
                        table
                        statusBar
                    }
                    .frame(minWidth: 620)
                    rightPanel
                        .frame(minWidth: 360, idealWidth: 420, maxWidth: 560)
                }
            }
        }
        .navigationTitle("")
        .onChange(of: filter) { _, _ in selection.removeAll() }
        .confirmationDialog(String(format: L("confirm.sendTitle"), Set(selectedQSOs.map(\.call)).count),
                            isPresented: $confirmSend) {
            Button(L("confirm.send")) { Task { await store.sendEmails(selectedQSOs) } }
            Button(L("cancel"), role: .cancel) {}
        }
        .task {
            store.restartAuto()
            store.restartUDP()
            store.restartMLDXWatch()
            if store.qsos.isEmpty && !settings.qrzApiKey.isEmpty && !settings.autoMode {
                await store.sync()
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            brand
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Filter.allCases) { f in
                        sidebarRow(f)
                    }
                }
                .padding(.horizontal, 10)
            }
            Spacer(minLength: 0)
            autoBadge
                .padding(.horizontal, 12)
                .padding(.top, 12)
            signature
                .padding(.bottom, 10)
                .padding(.top, 6)
        }
    }

    private var signature: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .foregroundStyle(LinearGradient(colors: [Color(hex: "#D97757"), Theme.callsign],
                                                startPoint: .top, endPoint: .bottom))
            Text("Made with AI Claude by ")
                .foregroundStyle(.secondary)
            + Text("IU6CWS")
                .fontWeight(.bold)
                .foregroundColor(Theme.callsign)
        }
        .font(.system(size: 10.5))
        .frame(maxWidth: .infinity)
        .help("QSL Manager – Made with AI Claude by IU6CWS")
    }

    private var brand: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9)
                    .fill(LinearGradient(colors: [Color(hex: settings.accentHex), Theme.navy],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "envelope.badge.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 36, height: 36)
            .shadow(color: Color(hex: settings.accentHex).opacity(0.4), radius: 5)
            VStack(alignment: .leading, spacing: 0) {
                Text("QSL Manager").font(.system(size: 15, weight: .bold))
                Text(settings.myCall).font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.callsign)
            }
            Spacer()
        }
    }

    private func sidebarRow(_ f: Filter) -> some View {
        let active = filter == f
        return Button {
            filter = f
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(active ? f.color : f.color.opacity(0.16))
                    Image(systemName: f.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(active ? Color.white : f.color)
                }
                .frame(width: 26, height: 26)
                Text(f.title)
                    .font(.system(size: 13, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Color.primary : Color.primary.opacity(0.85))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(store.count(f))")
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .foregroundStyle(active ? Color.white : f.color)
                    .background(Capsule().fill(active ? f.color : f.color.opacity(0.15)))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(active ? f.color.opacity(0.18) : Color.clear)
            )
            .overlay(alignment: .leading) {
                if active {
                    Capsule().fill(f.color).frame(width: 3, height: 20).offset(x: -1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var autoBadge: some View {
        Button {
            settings.autoMode.toggle(); store.restartAuto()
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(settings.autoMode ? Theme.auto : Color.gray)
                    .frame(width: 9, height: 9)
                    .shadow(color: settings.autoMode ? Theme.auto : .clear, radius: 4)
                VStack(alignment: .leading, spacing: 1) {
                    Text(settings.autoMode ? String(format: L("autoOn"), max(5, settings.autoInterval)) : L("autoOff"))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(2)
                    if settings.autoMode, let next = store.nextAutoRun {
                        Text(next, style: .time).font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10)
                .fill((settings.autoMode ? Theme.auto : Color.gray).opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder((settings.autoMode ? Theme.auto : Color.gray).opacity(0.35), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Action bar

    private var actionBar: some View {
        HStack(spacing: 8) {
            PillButton(title: L("act.sync"), symbol: "arrow.triangle.2.circlepath", color: Theme.sync,
                       active: store.busy, spinning: store.busy) {
                guard !store.busy else { return }
                Task { await store.sync() }
            }

            PillButton(title: nil, symbol: "checklist", color: Theme.select, help: L("act.selectPending")) {
                if filter != .pending && filter != .all { filter = .pending }
                DispatchQueue.main.async { selection = Set(store.list(.pending, search: search).map(\.id)) }
            }

            PillButton(title: nil, symbol: "person.crop.circle.badge.questionmark", color: Theme.lookup,
                       help: L("act.lookup")) {
                Task { await store.lookupEmails(selectedQSOs, force: true) }
            }
            .disabled(selection.isEmpty || store.busy)

            PillButton(title: L("act.sendEmail"), symbol: "paperplane.fill", color: Theme.email) {
                confirmSend = true
            }
            .disabled(selection.isEmpty || store.busy)

            PillMenu(title: L("act.print"), symbol: "printer.fill", color: Theme.print) { close in
                let list = selectedQSOs
                MenuRow(title: L("print.layoutA4"), symbol: "doc.on.doc", color: Theme.print) { close(); store.printCards(list, layout: .a4) }
                MenuRow(title: L("print.layoutCard"), symbol: "rectangle.portrait.on.rectangle.portrait", color: Theme.print) { close(); store.printCards(list, layout: .card) }
                Divider()
                MenuRow(title: L("act.savePDF") + " – A4", symbol: "arrow.down.doc", color: Theme.sync) { close(); store.savePDF(list, layout: .a4) }
                MenuRow(title: L("act.savePDF") + " – 14x9", symbol: "arrow.down.doc", color: Theme.sync) { close(); store.savePDF(list, layout: .card) }
                MenuRow(title: L("act.saveJPG"), symbol: "photo.on.rectangle", color: Theme.lookup) { close(); store.saveImages(list) }
            }
            .disabled(selection.isEmpty)

            PillMenu(title: L("act.markSent"), symbol: "checkmark.circle.fill", color: Theme.mark) { close in
                let list = selectedQSOs
                Group {
                    MenuRow(title: L("act.markSentEmail"), symbol: "envelope.fill", color: Filter.sentEmail.color) { close(); store.mark(list, method: .email) }
                    MenuRow(title: L("act.markSentPrint"), symbol: "printer.fill", color: Filter.sentPrint.color) { close(); store.mark(list, method: .print) }
                    MenuRow(title: L("act.markPending"), symbol: "clock.arrow.circlepath", color: Filter.pending.color) { close(); store.mark(list, method: nil) }
                    MenuRow(title: L("act.ignore"), symbol: "nosign", color: Filter.ignored.color) { close(); store.ignore(list) }
                }
                .disabled(list.isEmpty)
                Divider()
                MenuRow(title: L("act.markOld"), symbol: "calendar.badge.checkmark", color: Theme.select) {
                    close(); store.confirmAndMarkOldAsSent(); selection.removeAll()
                }
            }

            Spacer(minLength: 8)

            searchField

            PillButton(title: L("act.auto"), symbol: "bolt.fill", color: Theme.auto, active: settings.autoMode, toggle: true) {
                settings.autoMode.toggle(); store.restartAuto()
            }

            CoffeeButton()

            SettingsLink {
                PillLabel(title: nil, symbol: "gearshape.fill", color: Theme.settings)
            }
            .buttonStyle(.plain)
            .help(L("act.settings"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            LinearGradient(colors: [Theme.navy.opacity(0.28), Color(hex: settings.accentHex).opacity(0.16)],
                           startPoint: .leading, endPoint: .trailing)
        )
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(L("search"), text: $search)
                .textFieldStyle(.plain)
                .frame(width: 130)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
    }

    // MARK: - Table

    private var table: some View {
        Table(rows, selection: $selection) {
            TableColumn(L("col.status")) { q in
                let s = store.status(q)
                HStack(spacing: 4) {
                    Chip(text: s.label, color: s.color, symbol: s.symbol)
                    if q.confirmed {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.select).help(L("st.confirmed"))
                    }
                    ForEach(q.sources, id: \.self) { s in
                        Text(Theme.sourceName(s))
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .foregroundStyle(Theme.sourceColor(s))
                            .background(RoundedRectangle(cornerRadius: 4).fill(Theme.sourceColor(s).opacity(0.18)))
                    }
                }
            }
            .width(min: 170, ideal: 210)
            TableColumn(L("col.call")) { q in
                Text(q.call).font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.callsign)
            }
            .width(min: 80, ideal: 105)
            TableColumn(L("col.date")) { q in Text(q.displayDate).monospacedDigit() }
                .width(min: 80, ideal: 90)
            TableColumn(L("col.utc")) { q in Text(q.displayTime).monospacedDigit().foregroundStyle(Theme.utc) }
                .width(min: 45, ideal: 50)
            TableColumn(L("col.band")) { q in
                if !q.band.isEmpty { Chip(text: q.band, color: Theme.band(q.band)) }
            }
            .width(min: 50, ideal: 60)
            TableColumn(L("col.mode")) { q in Text(q.mode).font(.system(size: 12, weight: .medium)) }
                .width(min: 40, ideal: 55)
            TableColumn(L("col.rstR")) { q in Text(q.rstRcvd).monospacedDigit() }
                .width(min: 40, ideal: 48)
            TableColumn(L("col.rstS")) { q in Text(q.rstSent).monospacedDigit() }
                .width(min: 40, ideal: 48)
            TableColumn(L("col.name")) { q in Text(store.displayName(for: q)).lineLimit(1) }
                .width(min: 80, ideal: 140)
            TableColumn(L("col.email")) { q in
                if let e = store.email(for: q) {
                    Label(e, systemImage: "envelope.fill").labelStyle(.titleAndIcon)
                        .foregroundStyle(Theme.sync).lineLimit(1)
                } else if store.contacts[q.baseCall]?.lookedUp != nil {
                    Text("—").foregroundStyle(Filter.noEmail.color)
                } else {
                    Text("?").foregroundStyle(.tertiary)
                }
            }
            .width(min: 100, ideal: 190)
        }
        .contextMenu(forSelectionType: QSO.ID.self) { ids in
            let list = store.qsos.filter { ids.contains($0.id) }
            Button(L("act.sendEmail")) { Task { await store.sendEmails(list) } }
            Button(L("act.lookup")) { Task { await store.lookupEmails(list, force: true) } }
            Menu(L("act.print")) {
                Button(L("print.layoutA4")) { store.printCards(list, layout: .a4) }
                Button(L("print.layoutCard")) { store.printCards(list, layout: .card) }
            }
            Divider()
            Button(L("act.markSentEmail")) { store.mark(list, method: .email) }
            Button(L("act.markSentPrint")) { store.mark(list, method: .print) }
            Button(L("act.markPending")) { store.mark(list, method: nil) }
            Button(L("act.ignore")) { store.ignore(list) }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            if store.busy {
                ProgressView().controlSize(.small)
                Text(store.progressText).foregroundStyle(Theme.sync).lineLimit(1)
            } else {
                Chip(text: String(format: L("qsoCount"), rows.count), color: filter.color, symbol: filter.symbol)
            }
            if !selection.isEmpty {
                Chip(text: "\(selection.count) \(L("selected"))", color: Theme.mark, symbol: "checkmark")
            }
            Spacer()
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
            Text(L("lastSync") + ": " + (store.lastSync.map { DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short) } ?? L("never")))
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.bar)
    }

    // MARK: - Right panel

    private var previewGroup: [QSO]? {
        guard let first = selectedQSOs.first else { return nil }
        let same = selectedQSOs.filter { $0.call == first.call }
        return store.cardGroups(same).first
    }

    private func scaledCard<V: View>(_ v: V) -> some View {
        GeometryReader { geo in
            let s = geo.size.width / CardView.size.width
            v.scaleEffect(s, anchor: .topLeading)
                .frame(width: geo.size.width, height: CardView.size.height * s, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        }
        .aspectRatio(CardView.size.width / CardView.size.height, contentMode: .fit)
    }

    private var rightPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L("preview"), systemImage: "photo.artframe")
                    .font(.headline).foregroundStyle(Theme.callsign)
                Spacer()
                if !settings.frontImagePath.isEmpty {
                    Picker("", selection: $showFront) {
                        Text(L("side.back")).tag(false)
                        Text(L("side.front")).tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 150)
                }
            }
            if showFront, let front = CardDesign.from(settings).front {
                scaledCard(FrontView(image: front))
            } else if let g = previewGroup {
                scaledCard(CardRenderer.view(design: CardDesign.from(settings), qsos: g, toName: store.displayName(for: g[0])))
                if let e = store.email(for: g[0]) {
                    Chip(text: e, color: Theme.sync, symbol: "envelope.fill").textSelection(.enabled)
                }
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(colors: [Theme.navy.opacity(0.25), Color(hex: settings.accentHex).opacity(0.15)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    VStack(spacing: 8) {
                        Image(systemName: "rectangle.and.hand.point.up.left.filled")
                            .font(.system(size: 28)).foregroundStyle(Theme.callsign)
                        Text(L("preview.none")).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding()
                }
                .aspectRatio(CardView.size.width / CardView.size.height, contentMode: .fit)
            }

            Divider().padding(.vertical, 2)
            HStack {
                Label(L("activity"), systemImage: "list.bullet.rectangle.portrait")
                    .font(.headline).foregroundStyle(Theme.lookup)
                Spacer()
                Button(L("act.clearLog")) { store.log.removeAll(); store.save() }
                    .buttonStyle(.borderless).font(.caption)
            }
            List(store.log.reversed()) { e in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: logSymbol(e))
                        .foregroundStyle(logColor(e))
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.date, format: .dateTime.day().month().hour().minute())
                            .font(.caption2).foregroundStyle(.secondary)
                        Text(e.text).font(.caption)
                            .foregroundStyle(e.isError ? Color.red : Color.primary)
                            .textSelection(.enabled)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .padding(12)
    }

    private func logSymbol(_ e: LogEntry) -> String {
        if e.isError { return "exclamationmark.octagon.fill" }
        let t = e.text.lowercased()
        if t.contains("email") || t.contains("e-mail") || t.contains("mail") { return "paperplane.fill" }
        if t.contains("qrz") { return "arrow.triangle.2.circlepath" }
        if t.contains("stamp") || t.contains("print") { return "printer.fill" }
        return "checkmark.circle.fill"
    }

    private func logColor(_ e: LogEntry) -> Color {
        if e.isError { return .red }
        let t = e.text.lowercased()
        if t.contains("email") || t.contains("e-mail") || t.contains("mail") { return Theme.email }
        if t.contains("qrz") { return Theme.sync }
        if t.contains("stamp") || t.contains("print") { return Theme.print }
        return Theme.select
    }
}
