import SwiftUI

enum Tab: String, CaseIterable { case favorites = "Favorites", portfolio = "Portfolio" }

/// Wohin ein Suchtreffer hinzugefügt wird
enum SearchTarget { case favorites, portfolio, indexBar }

/// Was im Seitenpanel links angezeigt wird
enum SidePanel: Equatable {
    case detail(DetailRef, edit: Bool)
    case settings
    case news
}

/// Laufender Drag-Vorgang (eigene Umsetzung, da System-Drag im Menüleisten-Fenster unzuverlässig ist)
struct DragState: Equatable {
    var symbol: String
    var start: Int
    var offset: CGFloat
    var insertion: Int
}

private let rowHeight: CGFloat = 56
private let tileWidth: CGFloat = 96
private let tileSpacing: CGFloat = 8

struct ContentView: View {
    @EnvironmentObject var store: Store
    /// Großansicht: dasselbe Menüleisten-Fenster, fast bildschirmgroß (kein eigener Vollbild-Space)
    @State private var fullWindow = false
    @AppStorage("showIndices") private var showIndices = true
    @AppStorage("rowMetric") private var rowMetric = 0
    @AppStorage("hideTotal") private var hideTotal = false
    @AppStorage(RowButton.key) private var hiddenRowButtons = ""   // observe only: redraw the buttons
    @AppStorage("showMetric") private var showMetric = false   // Kennzahl-Auswahl neben dem Depotwert (Einstellungen)
    @AppStorage("starterDone") private var starterDone = false
    @AppStorage("introDone") private var introDone = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var query = ""
    @State private var tab: Tab = .favorites
    @State private var target: SearchTarget = .favorites
    @State private var side: SidePanel?          // Inhalt bleibt nach dem Schließen erhalten
    @State private var sideOpen = false
    @State private var listDrag: DragState?
    @State private var tileDrag: DragState?
    @State private var hovered: String?
    @State private var barFilter: BarKind?
    @State private var confirmDelete = false
    // Vom Nutzer gezogene Größe (bleibt erhalten)
    @AppStorage("panelHeight") private var panelHeight: Double = 620
    @AppStorage("listWidth") private var listWidth: Double = 380
    @AppStorage("sideWidth") private var sideWidth: Double = 460
    @State private var resizeStart: (h: Double, l: Double, s: Double)?
    @FocusState private var searchFocused: Bool

    private var totalWidth: CGFloat { sideOpen ? listW + sideW + 1 : listW }
    private var listW: CGFloat { CGFloat(listWidth) }
    private var sideW: CGFloat { CGFloat(sideWidth) }
    private var compactSize: CGSize { CGSize(width: totalWidth, height: CGFloat(panelHeight)) }

    /// Größe der Großansicht: sichtbarer Bildschirmbereich (ohne Menüleiste und Dock) mit Rand
    private var bigSize: CGSize {
        let s = AnchorView.current?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        let f = s?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 860)
        return CGSize(width: max(860, (f.width - 40).rounded()), height: max(620, (f.height - 30).rounded()))
    }

    @ViewBuilder
    private var sideContent: some View {
        switch side {
        case .detail(let ref, let edit):
            DetailView(ref: ref, startEditing: edit, startAlerts: alertFocus == ref.symbol, large: fullWindow) { setSide(open: false) }
                .id(ref.symbol + (edit ? "#e" : "") + (alertFocus == ref.symbol ? "#a" : ""))
        case .settings:
            SettingsView { setSide(open: false) }
        case .news:
            NewsView(large: fullWindow, onOpen: { open($0, $1) }) { setSide(open: false) }
        case nil:
            VStack(spacing: 8) {
                Image(systemName: "chart.xyaxis.line").font(.system(size: 34)).foregroundStyle(.tertiary)
                Text(t("Select a value on the left.")).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    var body: some View {
        Group {
            if fullWindow {
                // Großansicht: gleiches Design, nur groß – Details links, Liste rechts
                let size = bigSize
                HStack(spacing: 0) {
                    sideContent.frame(width: size.width - listW - 1, height: size.height)
                    splitter
                    mainPanel.frame(width: listW)
                }
                .frame(width: size.width, height: size.height)
            } else {
                HStack(spacing: 0) {
                    sideContent.frame(width: sideW)
                    splitter
                    mainPanel.frame(width: listW)
                }
                // Nur die Breite ändert sich: der sichtbare Ausschnitt wächst ruhig nach links
                .frame(width: totalWidth, height: CGFloat(panelHeight), alignment: .trailing)
                .clipped()
                .overlay { ResizeEdges(onDrag: dragResize, onEnd: { resizeStart = nil }) }
            }
        }
        .background(WindowAnchor())
        .overlay(alignment: .bottom) { importBanner }
        .onAppear { if (store.lastUpdate?.timeIntervalSinceNow ?? -999) < -10 { Task { await store.refresh() } } }
        .background {
            // Tastenkürzel: ⌘F Suche, Esc schließt Seitenleiste
            Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: .command).hidden()
            Button("") {
                if !query.isEmpty || target != .favorites { cancelSearch() } else { setSide(open: false) }
            }
            .keyboardShortcut(.cancelAction).hidden()
        }
    }

    @ViewBuilder
    private var importBanner: some View {
        if let msg = store.importMessage {
            HStack(spacing: 8) {
                Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(Color.accentColor)
                Text(msg).font(.system(size: 12)).lineLimit(3)
                Spacer()
                Button { store.importMessage = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(HoverButtonStyle()).foregroundStyle(.secondary)
            }
            .padding(10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .padding(10)
            .frame(width: listW)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func setSide(_ content: SidePanel? = nil, open: Bool) {
        if let content { side = content }
        if fullWindow {
            if !open { side = nil }
            return
        }
        sideOpen = open && side != nil   // ohne Animation: sofort da
        AnchorView.resize(to: compactSize)
    }

    private var openSymbol: String? {
        if sideOpen, case .detail(let r, _) = side { return r.symbol }
        return nil
    }

    /// Glocke gedrückt: Detail öffnet beim Kursalarm
    @State private var alertFocus: String?

    private func open(_ symbol: String, _ name: String, edit: Bool = false) {
        alertFocus = nil
        if openSymbol == symbol && !edit && !fullWindow { setSide(open: false); return }   // erneuter Klick schließt
        let ref = DetailRef(symbol: symbol, name: name)
        store.lastDetail = ref
        setSide(.detail(ref, edit: edit), open: true)
    }

    /// Zwischen normaler Größe und Großansicht umschalten (Fenster bleibt offen)
    private func toggleFullWindow() {
        if !fullWindow {
            if side == nil, let r = store.lastDetail ?? shownItems.first.map({ DetailRef(symbol: $0.symbol, name: $0.name) }) {
                side = .detail(r, edit: false)
            }
            sideOpen = true
        }
        fullWindow.toggle()
        AnchorView.resize(to: fullWindow ? bigSize : compactSize)
    }

    /// Seitenleiste ein-/ausblenden (zeigt den zuletzt geöffneten Inhalt)
    private func toggleSidebar() {
        if sideOpen { setSide(open: false); return }
        if side == nil, let r = store.lastDetail ?? shownItems.first.map({ DetailRef(symbol: $0.symbol, name: $0.name) }) {
            side = .detail(r, edit: false)
        }
        setSide(open: true)
    }

    private func startSearch(_ t: SearchTarget) {
        withAnimation(.easeInOut(duration: 0.2)) { target = t }
        searchFocused = true
    }

    private func cancelSearch() {
        query = ""
        withAnimation(.easeInOut(duration: 0.2)) { target = .favorites }
        searchFocused = false
    }

    /// Ziehen am linken/unteren Rand (Bildschirmpunkte): Höhe und Breite (Liste, bei offener Seitenleiste deren Breite)
    private func dragResize(_ d: CGSize) {
        let start = resizeStart ?? (panelHeight, listWidth, sideWidth)
        resizeStart = start
        let maxH = Double((AnchorView.current?.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 900) - 20
        panelHeight = min(max(start.h + d.height, 480), maxH)
        if sideOpen { sideWidth = min(max(start.s + d.width, 380), 1000) }
        else { listWidth = min(max(start.l + d.width, 340), 560) }
        AnchorView.resize(to: compactSize)
    }

    /// Middle divider: drag to move the border, the window width stays the same
    private var splitter: some View {
        Divider().opacity(0.5)
            .overlay {
                Color.clear.frame(width: 9).contentShape(Rectangle())
                    .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { g in
                            let start = resizeStart ?? (panelHeight, listWidth, sideWidth)
                            resizeStart = start
                            listWidth = Self.splitList(start.l, start.s, dx: Double(g.translation.width), keepTotal: !fullWindow)
                            if !fullWindow { sideWidth = start.l + start.s - listWidth }
                        }
                        .onEnded { _ in resizeStart = nil })
            }
    }

    /// New list width after dragging by dx (> 0 = right). keepTotal: the sidebar takes the rest (380…1000).
    static func splitList(_ l: Double, _ s: Double, dx: Double, keepTotal: Bool) -> Double {
        var lo = 340.0, hi = 560.0
        if keepTotal { lo = max(lo, l + s - 1000); hi = min(hi, l + s - 380) }
        return lo <= hi ? min(max(l - dx, lo), hi) : l
    }

    private func toggleNews() {
        if sideOpen && side == .news { setSide(open: false) } else { setSide(.news, open: true) }
    }

    private var mainPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                if !fullWindow {
                    Button(action: toggleSidebar) {
                        Image(systemName: "sidebar.left").font(.system(size: 14))
                    }
                    .buttonStyle(HoverButtonStyle())
                    .foregroundStyle(sideOpen ? Color.accentColor : Color.secondary)
                    .help(t(sideOpen ? "Hide sidebar" : "Show sidebar"))
                }
                Button(action: toggleFullWindow) {
                    Image(systemName: fullWindow ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13))
                }
                .buttonStyle(HoverButtonStyle())
                .foregroundStyle(.secondary)
                .help(t(fullWindow ? "Shrink" : "Enlarge"))
                searchField
            }
            if query.isEmpty && target == .favorites {
                HStack {
                    Picker("", selection: $tab) {
                        ForEach(Tab.allCases, id: \.self) { Text(t($0.rawValue)).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 220)
                    Spacer()
                    if tab == .portfolio {
                        Button { ImportActions.chooseFile() } label: {
                            Image(systemName: "tray.and.arrow.down").font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(HoverButtonStyle())
                        .help(t("Import a portfolio") + " (CSV)")
                        Button { startSearch(.portfolio) } label: {
                            Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(HoverButtonStyle())
                        .help(t("Add a position"))
                    }
                }

                if tab == .portfolio { depotSummary }
                list
            } else {
                searchArea
            }
            Divider().opacity(0.5)
            indicesHeader
            if showIndices { indicesBar }
            toolbar
        }
        .padding(14)
    }

    // MARK: Suche

    private var placeholder: String {
        switch target {
        case .favorites: return t("Search stock, ETF, symbol or ISIN")
        case .portfolio: return t("Search a value for your portfolio")
        case .indexBar: return t("Search an index or value for the bar")
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(placeholder, text: $query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onChange(of: query) { _, new in store.search(new) }
                .onExitCommand { cancelSearch() }
            if store.searching { ProgressView().controlSize(.small) }
            if !query.isEmpty || target != .favorites {
                Button { cancelSearch() } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7)
            .stroke(target == .favorites ? .clear : Color.accentColor.opacity(0.7), lineWidth: 1))
    }

    /// Gefilterte Treffer: beim Hinzufügen zur Leiste nur die gewählte Kategorie
    private var filteredResults: [SearchResult] {
        guard target == .indexBar, let k = barFilter else { return store.results }
        return store.results.filter { k.accepts(type: $0.type) }
    }

    private var modeTitle: String {
        switch target {
        case .favorites: return ""
        case .portfolio: return t("Add to portfolio") + (store.portfolios.count > 1 && store.activePortfolio != Store.allPortfolios ? " · " + store.activePortfolioName : "")
        case .indexBar: return t("Add to bar") + (barFilter.map { " · " + t($0.rawValue) } ?? "")
        }
    }

    private var searchArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            if target != .favorites {
                HStack {
                    Image(systemName: target == .portfolio ? "briefcase" : "rectangle.split.3x1")
                        .foregroundStyle(Color.accentColor)
                    Text(modeTitle).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button(t("Done")) { cancelSearch() }.buttonStyle(HoverButtonStyle()).font(.system(size: 12))
                }
                .transition(.opacity)
            }
            if query.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if target == .indexBar {
                            Text(t("Popular")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            FlowChips(items: Store.catalog.filter { barFilter == nil || BarKind.of($0.0) == barFilter }) { sym, name in
                                if store.inBar(sym) { store.removeIndex(sym) } else { store.addToBar(sym, name) }
                            } isOn: { store.inBar($0) }
                            Text(t("Or type above to search for anything else."))
                                .font(.system(size: 11)).foregroundStyle(.tertiary)
                        } else if target == .portfolio {
                            let candidates = store.favorites.filter { store.position($0) == nil }
                            if !candidates.isEmpty {
                                Text(t("From your favorites")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                ForEach(candidates) { it in
                                    HStack {
                                        Text(it.name).font(.system(size: 13)).lineLimit(1)
                                        Text(it.symbol).font(.system(size: 11)).foregroundStyle(.secondary)
                                        Spacer()
                                        Image(systemName: "plus.circle").foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 6).padding(.horizontal, 6)
                                    .background(hovered == "c:" + it.symbol ? Color.primary.opacity(0.06) : .clear,
                                                in: RoundedRectangle(cornerRadius: 6))
                                    .contentShape(Rectangle())
                                    .onHover { hovered = $0 ? "c:" + it.symbol : nil }
                                    .onTapGesture { open(it.symbol, it.name, edit: true) }
                                }
                            }
                            Text(t("Type a name, symbol or ISIN above."))
                                .font(.system(size: 11)).foregroundStyle(.tertiary)
                            ImportHint().padding(.top, 6)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                searchResults
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var searchResults: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if filteredResults.isEmpty && !store.searching {
                    Text(t("No results")).foregroundStyle(.secondary).padding(.top, 30)
                }
                ForEach(filteredResults) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                            Text("\(r.symbol) · \(r.type) · \(r.exchange)")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        addButton(r)
                    }
                    .padding(.vertical, 8).padding(.horizontal, 6)
                    .background(hovered == "s:" + r.symbol ? Color.primary.opacity(0.06) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                    .onHover { hovered = $0 ? "s:" + r.symbol : nil }
                    .onTapGesture { open(r.symbol, r.name) }
                    Divider().opacity(0.4)
                }
            }
        }
    }

    @ViewBuilder
    private func addButton(_ r: SearchResult) -> some View {
        switch target {
        case .indexBar:
            let inBar = store.indices.contains { $0.symbol == r.symbol }
            Button {
                if inBar { store.removeIndex(r.symbol) } else { store.addToBar(r.symbol, r.name) }
            } label: {
                Image(systemName: inBar ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 17)).foregroundStyle(inBar ? Color.up : .secondary)
            }
            .buttonStyle(.plain)
            .help(t(inBar ? "Remove from bar" : "Add to bar"))
        case .portfolio:
            let held = store.holdings.contains { $0.symbol == r.symbol }
            Button {
                open(r.symbol, r.name, edit: true)
            } label: {
                Image(systemName: held ? "briefcase.fill" : "plus.circle")
                    .font(.system(size: 16)).foregroundStyle(held ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help(t(held ? "Edit position" : "Add a position"))
        case .favorites:
            let fav = store.favorites.contains { $0.symbol == r.symbol }
            Button {
                var it = store.item(for: DetailRef(symbol: r.symbol, name: r.name))
                it.favorite.toggle()
                store.update(it)
            } label: {
                Image(systemName: fav ? "heart.fill" : "heart")
                    .font(.system(size: 16)).foregroundStyle(fav ? .primary : .secondary)
            }
            .buttonStyle(.plain)
            .help(t(fav ? "Remove from favorites" : "Add to favorites"))
        }
    }

    // MARK: Liste mit Drag & Drop

    private var shownItems: [Item] {
        tab == .favorites ? store.favorites : store.holdings
    }

    /// Erster Start: kurze, überspringbare Einführung (Menüleiste, Kürzel, Autostart, Notch)
    private var introCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(t("Welcome to Tickerbird")).font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(t("Skip")) { introDone = true }
                    .buttonStyle(HoverButtonStyle()).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            introLine("menubar.rectangle", t("Tickerbird lives in your menu bar. Click the chart icon at the top right to open it."))
            introLine("command", t("⌥⌘S opens Tickerbird from anywhere."))
            introLine("macbook", t("On a MacBook with a notch, menu bar icons can hide behind it when the bar is full. ⌥⌘S always works."))
            Divider()
            HStack {
                Image(systemName: "power").frame(width: 18).foregroundStyle(.secondary)
                Text(t("Open automatically when Mac starts")).font(.system(size: 11))
                Spacer()
                Toggle("", isOn: Binding(get: { store.launchAtLogin }, set: { _ = store.setLaunchAtLogin($0) }))
                    .toggleStyle(.switch).labelsHidden().controlSize(.mini)
            }
            HStack {
                Spacer()
                Button(t("Get started")) { introDone = true }
                    .buttonStyle(.borderedProminent).controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    /// Hinweis, wenn der Datenanbieter nicht liefert (kein/falscher Schlüssel, Limit)
    private func issueBanner(_ issue: MarketError) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "hourglass").foregroundStyle(.orange)
            Text(t(issue.message)).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(10)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }

    private func introLine(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon).frame(width: 18).foregroundStyle(.secondary)
            Text(text).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Erster Start: bekannte Werte zum Auswählen (nicht alles auf einmal)
    private var starterPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(t("Popular")).font(.system(size: 12, weight: .semibold))
                Spacer()
                Button(t("Done")) { starterDone = true }
                    .buttonStyle(.borderedProminent).controlSize(.small)
            }
            FlowChips(items: Store.defaultFavorites) { sym, name in
                store.toggleFavorite(sym, name)
            } isOn: { store.isFavorite($0) }
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    private var list: some View {
        let shown = shownItems
        return VStack(spacing: 8) {
            if !introDone { introCard }
            else if let issue = store.dataIssue { issueBanner(issue) }
            if introDone && tab == .favorites && !starterDone { starterPicker }
            listBody(shown)
        }
    }

    @ViewBuilder
    private func listBody(_ shown: [Item]) -> some View {
        Group {
            if shown.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Image(systemName: tab == .portfolio ? "briefcase" : "heart").font(.largeTitle)
                    Text(t(tab == .portfolio
                           ? "No positions yet.\nUse + to add one."
                           : "Search above and tap ♡ to add favorites."))
                        .multilineTextAlignment(.center)
                    if tab == .portfolio { ImportHint().padding(.top, 10) }
                    Spacer()
                }
                .foregroundStyle(.secondary).font(.system(size: 12))
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { idx, item in
                            row(item, idx: idx, shown: shown)
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func insertion(for idx: Int, delta: CGFloat, step: CGFloat, count: Int) -> Int {
        // ab halber Zeile/Kachel rückt die Einfügemarke eine Position weiter
        let k = delta >= 0
            ? idx + 1 + Int(floor((delta + step / 2) / step))
            : idx - Int(floor((-delta + step / 2) / step))
        return min(max(k, 0), count)
    }

    private func showsLine(_ drag: DragState?, at k: Int) -> Bool {
        guard let d = drag else { return false }
        return d.insertion == k && k != d.start && k != d.start + 1
    }

    private func row(_ item: Item, idx: Int, shown: [Item]) -> some View {
        let active = openSymbol == item.symbol
        let isDragged = listDrag?.symbol == item.symbol
        let isHover = hovered == item.symbol && listDrag == nil
        let offDepot = tab == .portfolio && store.hidden.contains(item.symbol)
        return StockRow(item: item, quote: store.quotes[item.symbol], showHolding: tab == .portfolio,
                        hoverActions: isHover ? AnyView(rowActions(item))
                            : offDepot ? AnyView(eyeButton(item)) : nil)
            .opacity(offDepot ? 0.4 : 1)
            .padding(.horizontal, 6)
            .frame(height: rowHeight)
            .background(
                RoundedRectangle(cornerRadius: 6).fill(
                    isDragged ? Color.primary.opacity(0.14)
                    : active ? Color.accentColor.opacity(0.25)
                    : isHover ? Color.primary.opacity(0.06) : .clear)
            )
            .overlay(alignment: .bottom) { if !isDragged { Divider().opacity(0.35) } }
            .overlay(alignment: .top) {
                if showsLine(listDrag, at: idx) { InsertLine(horizontal: true).offset(y: -2) }
            }
            .overlay(alignment: .bottom) {
                if idx == shown.count - 1 && showsLine(listDrag, at: shown.count) { InsertLine(horizontal: true).offset(y: 2) }
            }
            .shadow(color: .black.opacity(isDragged ? 0.5 : 0), radius: 8, y: 3)
            .scaleEffect(isDragged ? 1.02 : 1)
            .offset(y: isDragged ? listDrag!.offset : 0)
            .zIndex(isDragged ? 1 : 0)
            .contentShape(Rectangle())
            .onHover { hovered = $0 ? item.symbol : (hovered == item.symbol ? nil : hovered) }
            .onTapGesture { open(item.symbol, item.name) }
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { v in
                        let k = insertion(for: idx, delta: v.translation.height, step: rowHeight, count: shown.count)
                        listDrag = DragState(symbol: item.symbol, start: idx, offset: v.translation.height, insertion: k)
                    }
                    .onEnded { _ in
                        if let d = listDrag {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                store.moveItem(d.symbol, toInsertion: d.insertion, in: shown)
                                listDrag = nil
                            }
                        }
                    }
            )
            .contextMenu {
                Button(t("Details")) { open(item.symbol, item.name) }
                Button(t(item.held ? "Edit position" : "Add to portfolio")) { open(item.symbol, item.name, edit: true) }
                Button(t(item.pinned ? "Unpin" : "Pin")) { store.togglePin(item) }
                Button(t(store.menuBarSymbols.contains(item.symbol) ? "Remove from menu bar" : "Show in menu bar")) {
                    store.toggleMenuBar(item.symbol)
                }
                Button(t("Open in Stocks")) { Links.openStocks(item.symbol) }
                Divider()
                Button(t("Remove"), role: .destructive) {
                    if openSymbol == item.symbol { setSide(open: false) }
                    store.remove(item)
                }
            }
    }

    /// Auge: Position zählt im Depot mit (eye) oder nicht (eye.slash, Zeile blass)
    private func eyeButton(_ item: Item) -> some View {
        let off = store.hidden.contains(item.symbol)
        return IconButton(system: off ? "eye.slash" : "eye", tint: .secondary,
                          help: t(off ? "Show in portfolio" : "Hide from portfolio")) { store.toggleHidden(item) }
    }

    private func rowActions(_ item: Item) -> some View {
        HStack(spacing: 4) {
            if store.quotes[item.symbol]?.estimated == true {
                IconButton(system: "pencil", tint: .secondary, help: t("Edit price")) { store.manualEdit = item.symbol }
            }
            if RowButton.fav.on { IconButton(system: item.favorite ? "heart.fill" : "heart", tint: item.favorite ? .primary : .secondary,
                       help: t(item.favorite ? "Remove from favorites" : "Add to favorites")) {
                var it = item
                it.favorite.toggle()
                store.update(it)
            } }
            if RowButton.pin.on { IconButton(system: item.pinned ? "pin.fill" : "pin", tint: item.pinned ? .primary : .secondary,
                       help: t(item.pinned ? "Unpin" : "Pin")) { store.togglePin(item) } }
            if RowButton.bar.on {
                let shown = store.menuBarSymbols.contains(item.symbol)
                IconButton(system: "menubar.rectangle", tint: shown ? .accentColor : .secondary,
                           help: t(shown ? "Remove from menu bar" : "Show in menu bar")) { store.toggleMenuBar(item.symbol) }
            }
            if RowButton.alert.on { IconButton(system: store.hasAlert(item.symbol) ? "bell.fill" : "bell",
                       tint: store.hasAlert(item.symbol) ? .primary : .secondary,
                       help: t("Price alert")) {
                let wasOn = store.hasAlert(item.symbol)
                store.toggleDefaultAlert(item.symbol, name: item.name)
                if wasOn { return }   // zweiter Klick schaltet nur aus
                open(item.symbol, item.name, edit: true)   // edit: true, damit ein offenes Detail nicht zugeht
                alertFocus = item.symbol
            } }
            if tab == .portfolio && RowButton.eye.on { eyeButton(item) }
            if tab == .favorites && RowButton.add.on {
                IconButton(system: item.held ? "briefcase.fill" : "plus.circle",
                           tint: item.held ? .accentColor : .secondary,
                           help: t(item.held ? "Edit position" : "Add to portfolio")) {
                    open(item.symbol, item.name, edit: true)
                }
            }
        }
    }

    /// Welches Depot der Papierkorb löscht: das gewählte, oder das einzige vorhandene
    private var deleteTarget: Portfolio? {
        if store.activePortfolio != Store.allPortfolios { return store.portfolios.first { $0.id == store.activePortfolio } }
        return store.portfolios.count == 1 ? store.portfolios[0] : nil
    }

    private func metricName(_ m: Int) -> String {
        (m < 2 ? t("Today") : t("Since purchase")) + (m % 2 == 0 ? " %" : " " + store.displayCurrency)
    }

    /// Depotwert der gewählten Kennzahl
    private func depotMetric(_ cur: String) -> (text: String, value: Double?) {
        switch rowMetric {
        case 0, 1:
            let day = store.depotDayChange, prev = store.depotValue - day
            if rowMetric == 1 { return (Fmt.price(day, cur, signed: true), day) }
            return prev > 0 ? (Fmt.percent(day / prev * 100), day) : ("–", nil)
        default:
            guard let g = store.depotTotalGain else { return ("–", nil) }
            if rowMetric == 3 { return (Fmt.price(g, cur, signed: true), g) }
            let cost = store.depotCost
            return cost > 0 ? (Fmt.percent(g / cost * 100), g) : ("–", nil)
        }
    }

    private func finishRename() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        if let p = deleteTarget, !name.isEmpty { store.renamePortfolio(p.id, name) }
        renaming = false
    }

    private var depotSummary: some View {
        let cur = store.displayCurrency
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 2) {
                Menu {
                    Picker("", selection: $store.activePortfolio) {
                        Text(t("All portfolios")).tag(Store.allPortfolios)
                        Divider()
                        ForEach(store.portfolios) { Text($0.name).tag($0.id) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                    Divider()
                    Button(t("New portfolio…")) { setSide(.settings, open: true) }
                } label: {
                    Text(store.portfolios.count > 1 ? store.activePortfolioName : store.portfolios[0].name)
                        .font(.system(size: 12, weight: .semibold))
                }
                .menuStyle(.borderlessButton).fixedSize()
                .modifier(HoverBackground())
                .opacity(renaming ? 0 : 1)
                .overlay(alignment: .leading) {
                    if renaming {
                        TextField("", text: $newName, prompt: Text(deleteTarget?.name ?? "Trade Republic"))
                            .textFieldStyle(.roundedBorder).font(.system(size: 12))
                            .frame(width: 180)
                            .onSubmit(finishRename)
                            .onExitCommand { renaming = false }
                    }
                }
                Spacer()
                if confirmDelete {
                    Button(t("Cancel")) { confirmDelete = false }
                        .buttonStyle(HoverButtonStyle()).font(.system(size: 11))
                    Button(t("Delete portfolio")) {
                        if let p = deleteTarget { store.deletePortfolio(p.id) }
                        confirmDelete = false
                    }
                    .buttonStyle(HoverButtonStyle()).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.down)
                } else {
                    Button {
                        if renaming { finishRename() } else if let p = deleteTarget { newName = p.name; renaming = true }
                    } label: {
                        Image(systemName: renaming ? "checkmark" : "pencil").font(.system(size: 11))
                    }
                    .buttonStyle(HoverButtonStyle())
                    .foregroundStyle(.secondary)
                    .disabled(deleteTarget == nil)
                    .help(t("Rename portfolio"))
                    Button { renaming = false; confirmDelete = true } label: {
                        Image(systemName: "trash").font(.system(size: 11))
                    }
                    .buttonStyle(HoverButtonStyle())
                    .foregroundStyle(.secondary)
                    .disabled(deleteTarget == nil)
                    .help(t("Delete portfolio"))
                }
            }
            if confirmDelete {
                Text(t("All positions in this portfolio will be removed."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            HStack(alignment: .top) {
                // Großer Wert, Auge direkt dahinter, Tagesänderung darunter (ohne Wort „Depotwert“)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(hideTotal ? "••••••" : Fmt.price(store.depotValue, cur))
                            .font(.system(size: 26, weight: .bold)).monospacedDigit()
                            .help(t("Portfolio value"))
                        Button { hideTotal.toggle() } label: {
                            Image(systemName: hideTotal ? "eye.slash" : "eye").font(.system(size: 13))
                                .frame(width: 22, height: 22).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).foregroundStyle(.tertiary)
                        .help(t(hideTotal ? "Show portfolio value" : "Hide portfolio value"))
                    }
                    if !showMetric {
                        let day = store.depotDayChange, prev = store.depotValue - day
                        HStack(spacing: 5) {
                            Text((hideTotal ? "" : Fmt.price(day, cur, signed: true) + " ")
                                 + (prev > 0 ? (hideTotal ? "" : "(") + Fmt.percent(day / prev * 100) + (hideTotal ? "" : ")") : ""))
                                .foregroundStyle(Color.trend(day)).fontWeight(.semibold)
                            Text(t("Today")).foregroundStyle(.secondary)
                        }
                        .font(.system(size: 12)).monospacedDigit()
                    }
                    if !hideTotal, let d = store.depotDividends {
                        Text("\(t("Dividends p.a.")) ≈ \(Fmt.price(d, cur))").font(.system(size: 11))
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                Spacer()
                if showMetric { VStack(alignment: .trailing, spacing: 2) {
                    // Gewählte Kennzahl (gilt auch für alle Zeilen)
                    Menu {
                        Picker("", selection: $rowMetric) {
                            ForEach(0..<4) { Text(metricName($0)).tag($0) }
                        }
                        .pickerStyle(.inline).labelsHidden()
                    } label: {
                        HStack(spacing: 3) {
                            Text(metricName(rowMetric))
                            Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .semibold))
                        }
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .modifier(HoverBackground())
                    let m = depotMetric(cur)
                    Text(hideTotal && rowMetric % 2 == 1 ? "••••" : m.text).foregroundStyle(m.value.map(Color.trend) ?? Color.secondary).monospacedDigit()
                } }
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: Indexleiste mit Drag & Drop

    private var barItems: [Item] {
        guard let f = barFilter else { return store.indices }
        return store.indices.filter { BarKind.of($0.symbol) == f }
    }

    /// Indexleiste ein-/ausklappen
    private var indicesHeader: some View {
        Button {
            showIndices.toggle()
        } label: {
            HStack(spacing: 4) {
                Spacer()
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(showIndices ? 0 : 180))
                    .padding(.horizontal, 10).padding(.vertical, 2)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(.secondary)
        .help(t(showIndices ? "Hide indices" : "Show indices"))
    }

    private var indicesBar: some View {
        let list = barItems
        let kinds = BarKind.allCases.filter { k in store.indices.contains { BarKind.of($0.symbol) == k } }
        return VStack(alignment: .leading, spacing: 6) {
            if kinds.count > 1 {
                HStack(spacing: 4) {
                    chip(t("All"), selected: barFilter == nil) { barFilter = nil }
                    ForEach(kinds) { k in chip(t(k.rawValue), selected: barFilter == k) { barFilter = k } }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: tileSpacing) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { idx, it in
                        indexTile(it, idx: idx, shown: list)
                    }
                    Button { startSearch(.indexBar) } label: {
                        Image(systemName: "plus").font(.system(size: 14, weight: .semibold))
                            .frame(width: 40, height: 52)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help(t("Add an index or value to the bar"))
                }
                .padding(.vertical, 2).padding(.horizontal, 3)
            }
            .scrollIndicators(.never)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 10, weight: .medium))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(selected ? Color.accentColor.opacity(0.85) : Color.primary.opacity(0.07)))
                .foregroundStyle(selected ? Color.white : Color.secondary)
        }
        .buttonStyle(.plain)
    }

    private func indexTile(_ idx: Item, idx i: Int, shown: [Item]) -> some View {
        let count = shown.count
        let sym = idx.symbol, name = idx.name
        let active = openSymbol == sym
        let isDragged = tileDrag?.symbol == sym
        return VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            if let q = store.quotes[sym] {
                Text(Fmt.number(q.price)).font(.system(size: 11)).monospacedDigit().lineLimit(1)
                Text(Fmt.percent(q.changePercent))
                    .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(Color.trend(q.change))
            } else {
                Text("–").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .frame(width: tileWidth - 16, alignment: .leading)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(isDragged ? Color.primary.opacity(0.18)
                    : active ? Color.accentColor.opacity(0.25)
                    : Color.primary.opacity(hovered == "i:" + sym ? 0.1 : 0.06),
                    in: RoundedRectangle(cornerRadius: 7))
        .overlay(alignment: .leading) {
            if showsLine(tileDrag, at: i) { InsertLine(horizontal: false).offset(x: -5) }
        }
        .overlay(alignment: .trailing) {
            if i == count - 1 && showsLine(tileDrag, at: count) { InsertLine(horizontal: false).offset(x: 5) }
        }
        .shadow(color: .black.opacity(isDragged ? 0.5 : 0), radius: 6, y: 2)
        .offset(x: isDragged ? tileDrag!.offset : 0)
        .zIndex(isDragged ? 1 : 0)
        .contentShape(Rectangle())
        .onHover { hovered = $0 ? "i:" + sym : (hovered == "i:" + sym ? nil : hovered) }
        .onTapGesture { open(sym, name) }
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { v in
                    let k = insertion(for: i, delta: v.translation.width, step: tileWidth + tileSpacing, count: count)
                    tileDrag = DragState(symbol: sym, start: i, offset: v.translation.width, insertion: k)
                }
                .onEnded { _ in
                    if let d = tileDrag {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.moveIndex(d.symbol, toInsertion: d.insertion, in: shown)
                            tileDrag = nil
                        }
                    }
                }
        )
        .contextMenu {
            Button(t("Details")) { open(sym, name) }
            Button(t("Remove from bar"), role: .destructive) { store.removeIndex(sym) }
            Divider()
            Button(t("Restore default indices")) { store.resetIndices() }
        }
    }

    // MARK: Werkzeugleiste

    private var toolbar: some View {
        HStack(spacing: 2) {
            Button { store.broker.open() } label: {
                Label(store.broker.name, systemImage: "building.columns")
            }
            .help(t("Open") + " " + store.broker.name)

            Menu {
                Section(t("Default broker")) {
                    Picker("", selection: $store.brokerID) {
                        ForEach(Broker.all) { b in
                            Text(b.name).tag(b.id)
                        }
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .modifier(HoverBackground())
            .help(t("Choose broker"))

            Spacer()
            if let d = store.lastUpdate {
                HStack(spacing: 4) {
                    Circle().fill(store.loading ? Color.orange : Color.up).frame(width: 6, height: 6)
                    Text(d.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(L.locale)))
                }
                .font(.system(size: 10)).foregroundStyle(.secondary)
                .help(t("Updates automatically"))
                .padding(.trailing, 4)
            }
            Button(action: toggleNews) {
                Image(systemName: "newspaper")
            }
            .foregroundStyle(sideOpen && side == .news ? Color.accentColor : Color.primary)
            .help(t("News"))
            Button {
                if sideOpen && side == .settings { setSide(open: false) } else { setSide(.settings, open: true) }
            } label: {
                Image(systemName: "gearshape")
            }
            .help(t("Settings"))
        }
        .buttonStyle(HoverButtonStyle())
        .font(.system(size: 12))
        .labelStyle(.titleAndIcon)
    }
}

/// Einfügemarke beim Verschieben
struct InsertLine: View {
    let horizontal: Bool
    var body: some View {
        Group {
            if horizontal {
                HStack(spacing: 0) {
                    Circle().stroke(Color.accentColor, lineWidth: 2).frame(width: 7, height: 7)
                    Rectangle().fill(Color.accentColor).frame(height: 2)
                }
            } else {
                VStack(spacing: 0) {
                    Circle().stroke(Color.accentColor, lineWidth: 2).frame(width: 7, height: 7)
                    Rectangle().fill(Color.accentColor).frame(width: 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Buttons shown when hovering a row; each can be turned off in Settings
enum RowButton: String, CaseIterable {
    case fav, pin, bar, alert, eye, add
    static let key = "hiddenRowButtons"   // turned-off buttons, comma-separated
    var label: String {
        switch self {
        case .fav: t("Favorites")
        case .pin: t("Pin")
        case .bar: t("Show in menu bar")
        case .alert: t("Price alert")
        case .eye: t("Hide from portfolio")
        case .add: t("Add to portfolio")
        }
    }
    var on: Bool { !(UserDefaults.standard.string(forKey: Self.key) ?? "").split(separator: ",").contains(Substring(rawValue)) }
}

struct IconButton: View {
    let system: String
    var tint: Color = .secondary
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 12, weight: .medium))
                .frame(width: 24, height: 24)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain).foregroundStyle(tint)
        .help(help)
    }
}

// MARK: Zeile

struct StockRow: View {
    @EnvironmentObject var store: Store
    let item: Item
    let quote: Quote?
    let showHolding: Bool
    var hoverActions: AnyView? = nil
    /// 0 Tag %, 1 Tag absolut, 2 seit Kauf %, 3 seit Kauf absolut (gilt für alle Zeilen)
    @AppStorage("rowMetric") private var metric = 0
    @AppStorage("hideTotal") private var hideTotal = false
    /// Depotwert ausgeblendet: auch Stückzahl, Positionswert und Gewinn verbergen
    private var masked: Bool { showHolding && hideTotal }

    /// Text, Vorzeichenwert (für die Farbe) und Bezeichnung der gewählten Kennzahl
    private func badge(_ q: Quote) -> (text: String, value: Double?, label: String) {
        let pos = showHolding ? store.position(item) : nil
        let shares = pos?.shares ?? 0
        let cur = store.displayCurrency
        func money(_ v: Double) -> String {
            store.toDisplay(v, q.currency).map { Fmt.price($0, cur, signed: true) } ?? Fmt.price(v, q.currency, signed: true)
        }
        switch showHolding ? metric : metric % 2 {
        case 1:
            let v = showHolding ? q.change * shares : q.change
            return (money(v), v, "Today")
        case 2, 3:
            guard let buy = pos?.buyPrice, buy > 0 else { return ("–", nil, "Since purchase") }
            let v = (q.price - buy) * shares
            return (metric == 2 ? Fmt.percent((q.price / buy - 1) * 100) : money(v), v, "Since purchase")
        default:
            return (Fmt.percent(q.changePercent), q.change, "Today")
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    if item.pinned {
                        Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.primary)
                    }
                    Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    if store.alerts.contains(where: { $0.symbol == item.symbol && $0.active }) {
                        Image(systemName: "bell.fill").font(.system(size: 8)).foregroundStyle(.primary)
                    }
                }
                Text((showHolding ? "\(masked ? "••••" : Fmt.shares(store.position(item)?.shares ?? 0)) \(t("sh.")) · \(item.symbol)" : item.symbol)
                     + (quote?.estimated == true ? " · ≈ " + t("estimated") : ""))
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    .help(quote?.estimated == true ? t("Price entered by you, no live quote.") : "")
            }
            Spacer(minLength: 4)
            if let hoverActions {
                hoverActions
            } else if let q = quote, q.closes.count > 2 {
                Sparkline(values: q.closes, baseline: q.previousClose)
                    .stroke(Color.trend(q.change), lineWidth: 1.2)
                    .frame(width: 54, height: 22)
            }
            VStack(alignment: .trailing, spacing: 3) {
                if let q = quote {
                    let raw = showHolding ? q.price * (store.position(item)?.shares ?? 0) : q.price
                    let converted = store.toDisplay(raw, q.currency)
                    Text(masked ? "••••••" : converted.map { Fmt.price($0, store.displayCurrency) } ?? Fmt.price(raw, q.currency))
                        .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    let m = badge(q)
                    Button {
                        metric = (metric + 1) % (showHolding ? 4 : 2)
                    } label: {
                        Text(masked && metric > 0 ? "••••" : m.text)
                            .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(.white)
                            .frame(minWidth: 62, alignment: .trailing)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(m.value.map(Color.trend) ?? Color.gray, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .help(t(m.label) + " – " + t("Click to switch the value"))
                } else if store.noQuote.contains(item.symbol) {
                    Text(t("No quote"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .help(t("Your data source has no quote for this listing."))
                    Button(t("Enter price")) { store.manualEdit = item.symbol }
                        .buttonStyle(.link).font(.system(size: 11))
                } else {
                    ProgressView().controlSize(.small)
                }
            }
        }
        .popover(isPresented: Binding(get: { store.manualEdit == item.symbol },
                                      set: { if !$0 && store.manualEdit == item.symbol { store.manualEdit = nil } }),
                 arrowEdge: .trailing) {
            ManualQuoteEditor(item: item).environmentObject(store)
        }
    }
}

/// Kurs selbst eintragen, optional mit Referenz fortschreiben
struct ManualQuoteEditor: View {
    @EnvironmentObject var store: Store
    let item: Item
    @State private var priceText = ""
    @State private var ref: String?
    @State private var refName: String?
    @State private var saving = false
    @State private var searchText = ""
    @State private var found: [SearchResult] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var failed = false
    private static let other = "\u{1}other"

    private var currency: String { SymbolInfo.currency(item.symbol) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Text(t("No live quote for this listing. Enter the current price, e.g. from your broker."))
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField(t("Price"), text: $priceText).textFieldStyle(.roundedBorder).frame(width: 110)
                    .onSubmit(save)
                Text(currency).foregroundStyle(.secondary)
            }
            Picker(t("Follows"), selection: $ref) {
                ForEach(ManualQuote.refs, id: \.name) { r in Text(t(r.name)).tag(r.symbol) }
                if let ref, ref != Self.other, !ManualQuote.refs.contains(where: { $0.symbol == ref }) {
                    Text(refName ?? ref).tag(Optional(ref))
                }
                Divider()
                Text(t("Other value…")).tag(Optional(Self.other))
            }
            .onChange(of: ref) { _, new in
                failed = false
                if ManualQuote.refs.contains(where: { $0.symbol == new }) { refName = nil }
            }
            if ref == Self.other {
                TextField(t("Search stock, ETF, symbol or ISIN"), text: $searchText).textFieldStyle(.roundedBorder)
                    .onChange(of: searchText) { _, q in search(q) }
                ForEach(found.prefix(5)) { r in
                    Button {
                        ref = r.symbol; refName = r.name; searchText = ""; found = []
                    } label: {
                        HStack {
                            Text(r.name).lineLimit(1)
                            Spacer()
                            Text(r.symbol).foregroundStyle(.secondary)
                        }
                        .font(.system(size: 11)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if failed {
                Text(t("No quote for this reference. Please choose another one."))
                    .font(.system(size: 11)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Text(t("The price then moves with the chosen reference until you change it."))
                .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if store.manualQuotes[item.symbol] != nil {
                    Button(t("Remove"), role: .destructive) {
                        store.removeManual(item.symbol); store.manualEdit = nil
                    }
                }
                Spacer()
                Button(t("Cancel")) { store.manualEdit = nil }
                Button(t("Save"), action: save).keyboardShortcut(.defaultAction)
                    .disabled(saving || (parseNumber(priceText) ?? 0) <= 0 || ref == Self.other)
            }
        }
        .padding(14).frame(width: 290)
        .onAppear {
            if let m = store.manualQuotes[item.symbol] {
                ref = m.ref; refName = m.refName
                let now = store.quotes[item.symbol]?.price ?? m.price
                priceText = Fmt.number(now)
            } else {
                ref = Store.suggestedRef(item.name)
            }
        }
    }

    private func save() {
        guard let p = parseNumber(priceText), p > 0, !saving, ref != Self.other else { return }
        saving = true
        Task {
            let ok = await store.setManual(item.symbol, price: p, ref: ref, refName: refName)
            saving = false
            if ok { store.manualEdit = nil } else { failed = true }
        }
    }

    private func search(_ q: String) {
        searchTask?.cancel()
        let text = q.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else { found = []; return }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let r = (try? await Market.search(text)) ?? []
            if !Task.isCancelled { found = r.filter { $0.symbol != item.symbol } }
        }
    }
}

struct Sparkline: Shape {
    let values: [Double]
    let baseline: Double

    func path(in rect: CGRect) -> Path {
        let lo = min(values.min() ?? 0, baseline), hi = max(values.max() ?? 1, baseline)
        let span = max(hi - lo, 0.0001)
        var p = Path()
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: rect.width * CGFloat(i) / CGFloat(values.count - 1),
                             y: rect.height * (1 - CGFloat((v - lo) / span)))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        return p
    }
}

func parseNumber(_ s: String) -> Double? {
    var t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "")
    if t.contains(",") && t.contains(".") {
        // 1.234,56 (de) oder 1,234.56 (en)
        if t.lastIndex(of: ",")! > t.lastIndex(of: ".")! {
            t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else {
            t = t.replacingOccurrences(of: ",", with: "")
        }
    } else if t.contains(",") {
        t = t.replacingOccurrences(of: ",", with: ".")
    }
    return Double(t)
}
