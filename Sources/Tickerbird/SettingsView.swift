import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: Store
    var onClose: () -> Void
    @State private var loginError: String?
    @State private var confirmQuit = false
    @AppStorage("quitHintOff") private var quitHintOff = false
    @AppStorage("hideTotal") private var hideTotal = false
    @AppStorage("showMetric") private var showMetric = false
    @AppStorage(RowButton.key) private var hiddenRowButtons = RowButton.defaultHidden
    @State private var menuPicker = false
    @AppStorage(NewsNotify.key) private var newsNotify = true
    @State private var notifyDenied = false
    @AppStorage("settingsPage") private var page = 0
    @State private var sources = NewsSources.enabled
    @State private var moreCountries = false
    @State private var newPortfolio = ""
    @State private var backupMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(t("Settings")).font(.system(size: 20, weight: .bold))
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.subheadline.weight(.bold))
                            .frame(width: 22, height: 22)
                            .background(Color(nsColor: .systemFill), in: Circle())
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                }

                Picker("", selection: $page) {
                    Text(t("General")).tag(0)
                    Text(t("Portfolio")).tag(1)
                    Text(t("Backup")).tag(2)
                    Text(t("About")).tag(3)
                }
                .pickerStyle(.segmented).labelsHidden().id(store.language)

                if page == 0 {
                    Section2(title: t("General")) {
                        row(t("Appearance")) {
                            Picker("", selection: $store.appearance) {
                                Text(t("System")).tag("system")
                                Text(t("Light")).tag("light")
                                Text(t("Dark")).tag("dark")
                            }
                            .pickerStyle(.segmented).labelsHidden().frame(width: 190).id(store.language)
                        }
                        row(t("Language")) {
                            Picker("", selection: $store.language) {
                                ForEach(L.languages, id: \.code) { Text($0.name).tag($0.code) }
                            }
                            .labelsHidden().frame(width: 150)
                        }
                        row(t("Display currency")) {
                            Picker("", selection: $store.displayCurrency) {
                                ForEach(Store.currencies, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden().frame(width: 150)
                        }
                        row(t("Preferred exchange")) {
                            Picker("", selection: $store.market) {
                                ForEach(Store.markets, id: \.code) { m in
                                    Text(L.locale.localizedString(forRegionCode: m.code) ?? m.code).tag(m.code)
                                }
                            }
                            .labelsHidden().frame(width: 150)
                        }
                        Text(t("Used to pick the listing when importing by ISIN and to sort search results."))
                            .font(.subheadline).foregroundStyle(.secondary)
                        row(t("Open automatically when Mac starts")) {
                            Toggle("", isOn: Binding(
                                get: { store.launchAtLogin },
                                set: { loginError = store.setLaunchAtLogin($0) }
                            ))
                            .toggleStyle(.switch).labelsHidden().controlSize(.small)
                        }
                        if let loginError {
                            Text(loginError).font(.caption).foregroundStyle(Color.down)
                        }
                        row(t("Keyboard shortcut ⌥⌘S")) {
                            Toggle("", isOn: $store.hotkeyEnabled)
                                .toggleStyle(.switch).labelsHidden().controlSize(.small)
                        }
                        Text(t("⌥⌘S opens Tickerbird from anywhere. Inside: ⌘F search, Esc closes the side panel."))
                            .font(.subheadline).foregroundStyle(.secondary)
                        row(t("Window size")) {
                            Button(t("Reset")) {
                                let d = UserDefaults.standard
                                d.set(620.0, forKey: "panelHeight"); d.set(380.0, forKey: "listWidth"); d.set(460.0, forKey: "sideWidth")
                                AnchorView.resize(to: CGSize(width: 380 + 460 + 1, height: 620))
                            }
                        }
                        Text(t("Drag the corner at the bottom left to change the size. Tickerbird keeps it."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                if page == 0 {
                    Section2(title: t("Prices")) {
                        row(t("Refresh every")) {
                            Picker("", selection: $store.refreshInterval) {
                                Text("15 s").tag(15.0)
                                Text("30 s").tag(30.0)
                                Text("1 min").tag(60.0)
                                Text("5 min").tag(300.0)
                            }
                            .labelsHidden().frame(width: 150)
                        }
                        row(t("Show in menu bar")) {
                            // Eigenes Popover statt Menu: bleibt bei Mehrfachauswahl offen, schließt bei Klick daneben
                            Button { menuPicker.toggle() } label: {
                                HStack {
                                    Text(store.menuBarSymbols.isEmpty ? t("Icon only")
                                         : store.menuBarSymbols.count == 1 ? (store.items + store.indices).first { $0.symbol == store.menuBarSymbols[0] }?.name ?? store.menuBarSymbols[0]
                                         : "\(store.menuBarSymbols.count) " + t("selected"))
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                                }
                                .frame(width: 136)
                            }
                            .popover(isPresented: $menuPicker, arrowEdge: .bottom) { menuBarPicker }
                        }
                        Text(t("Prices, positions and portfolio totals are shown in the display currency. Charts use the trading currency."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                if page == 1 {
                    Section2(title: t("Portfolio")) {
                        row(t("Hide portfolio value")) {
                            Toggle("", isOn: $hideTotal).toggleStyle(.switch).labelsHidden().controlSize(.small)
                        }
                        Text(t("Same as the eye next to the total.")).font(.subheadline).foregroundStyle(.secondary)
                        row(t("Show change selector")) {
                            Toggle("", isOn: $showMetric).toggleStyle(.switch).labelsHidden().controlSize(.small)
                        }
                        Text(t("Choose between Today % / Today and Since purchase next to the portfolio value."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                if page == 0 {
                    Section2(title: t("Row buttons")) {
                        ForEach(RowButton.allCases, id: \.self) { b in
                            row(b.label) {
                                Toggle("", isOn: Binding(get: { !hiddenRowButtons.split(separator: ",").contains(Substring(b.rawValue)) }, set: { on in
                                    var off = Set(hiddenRowButtons.split(separator: ",").map(String.init))
                                    if on { off.remove(b.rawValue) } else { off.insert(b.rawValue) }
                                    hiddenRowButtons = off.sorted().joined(separator: ",")
                                }))
                                .toggleStyle(.switch).labelsHidden().controlSize(.small)
                            }
                        }
                        Text(t("Choose which buttons appear when you point at a row. Right-click a row for all actions."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                if page == 0 {
                    Section2(title: t("News sources")) {
                        Text(t("Headlines for your values in the side panel and in the details come from these sources (directly or via Google News)."))
                            .font(.subheadline).foregroundStyle(.secondary)
                        row(t("Notify me about new headlines")) {
                            Toggle("", isOn: $newsNotify).toggleStyle(.switch).labelsHidden().controlSize(.small)
                        }
                        .task(id: newsNotify) { notifyDenied = newsNotify ? !(await NewsNotify.allowed()) : false }
                        Text(t("Looks for new headlines about your values every 10 minutes, even when the window is closed."))
                            .font(.subheadline).foregroundStyle(.secondary)
                        if notifyDenied {
                            Text(t("Notifications for Tickerbird are turned off in System Settings."))
                                .font(.subheadline).foregroundStyle(Color.down)
                            Button(t("Open System Settings")) {
                                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(Bundle.main.bundleIdentifier ?? "")")!)
                            }
                            .buttonStyle(.link).font(.subheadline)
                        }
                        let home = NewsSources.homeCountry
                        let countries = NewsSources.catalog.sorted { ($0.code == home ? 0 : 1) < ($1.code == home ? 0 : 1) }
                        ForEach(countries.prefix(moreCountries ? countries.count : 1), id: \.code) { c in
                            Text(L.locale.localizedString(forRegionCode: c.code) ?? c.code)
                                .font(.callout.weight(.semibold)).padding(.top, 4)
                            FlowChips(items: c.sources.map { ($0.domain, $0.name) }) { domain, _ in
                                if let i = sources.firstIndex(of: domain) { sources.remove(at: i) } else { sources.append(domain) }
                                NewsSources.enabled = sources
                            } isOn: { sources.contains($0) }
                        }
                        HStack {
                            Button(t(moreCountries ? "Fewer countries" : "More countries")) { moreCountries.toggle() }
                            Spacer()
                            Button(t("Restore default")) { NewsSources.reset(); sources = NewsSources.enabled }
                        }
                        .buttonStyle(.link).font(.subheadline).padding(.top, 4)
                        if sources.isEmpty {
                            Text(t("No source selected: headlines from all sources."))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }

                if page == 0 {
                    Section2(title: t("Bar")) {
                        Text(t("Choose what appears in the bar at the bottom. Drag tiles there to reorder."))
                            .font(.subheadline).foregroundStyle(.secondary)
                        ForEach(BarKind.allCases) { kind in
                            Text(t(kind.rawValue)).font(.callout.weight(.semibold)).padding(.top, 4)
                            FlowChips(items: Store.catalog.filter { BarKind.of($0.0) == kind }) { sym, name in
                                if store.inBar(sym) { store.removeIndex(sym) } else { store.addToBar(sym, name) }
                            } isOn: { store.inBar($0) }
                        }
                        Button(t("Restore default")) { store.resetIndices() }
                            .buttonStyle(.link).font(.subheadline).padding(.top, 4)
                    }
                }

                if page == 1 {
                    Section2(title: t("Portfolios")) {
                        ForEach(store.portfolios) { p in
                            HStack {
                                TextField("", text: Binding(get: { p.name }, set: { store.renamePortfolio(p.id, $0) }))
                                    .textFieldStyle(.plain)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Color(nsColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                                if store.portfolios.count > 1 {
                                    Button { store.deletePortfolio(p.id) } label: { Image(systemName: "trash") }
                                        .buttonStyle(HoverButtonStyle()).foregroundStyle(.secondary)
                                        .help(t("Delete portfolio"))
                                }
                            }
                        }
                        HStack {
                            TextField(t("New portfolio, e.g. Trade Republic"), text: $newPortfolio)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color(nsColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                                .onSubmit(addPortfolio)
                            Button(t("Add"), action: addPortfolio).controlSize(.small)
                                .disabled(newPortfolio.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }

                if page == 2 {
                    Section2(title: t("Backup")) {
                        HStack {
                            Button(t("Export…"), action: exportBackup)
                            Button(t("Import…"), action: importBackup)
                            Spacer()
                        }
                        .controlSize(.small)
                        Text(backupMessage ?? t("Saves favorites, portfolios, bar and alerts as a file."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                if page == 1 {
                    Section2(title: t("Import a portfolio")) {
                        ImportHint()
                    }
                }

                if page == 1 {
                    Section2(title: t("Broker")) {
                        row(t("Default broker")) {
                            Picker("", selection: $store.brokerID) {
                                ForEach(Broker.all) { Text($0.name).tag($0.id) }
                            }
                            .labelsHidden().frame(width: 150)
                        }
                        Text(t("Opens the broker's app if it is installed, otherwise its official login page in your browser. Your browser keeps you signed in – Tickerbird never stores login data."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                if page == 3 {
                    Section2(title: t("About")) {
                        HStack(spacing: 10) {
                            Image(systemName: "chart.xyaxis.line").font(.title).foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tickerbird").font(.body.weight(.semibold))
                                Text(t("Version") + " " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Text(t("Data: Yahoo Finance, partly delayed")).font(.subheadline).foregroundStyle(.secondary)
                        Text(t("No investment advice. All information without guarantee."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Spacer()
                    Button(t("Quit Tickerbird")) {
                        if quitHintOff { NSApp.terminate(nil) } else { confirmQuit = true }
                    }
                        .controlSize(.small)
                }
                .confirmationDialog(t("Quit Tickerbird?"), isPresented: $confirmQuit) {
                    Button(t("Quit"), role: .destructive) { NSApp.terminate(nil) }
                    Button(t("Quit, don't show again")) { quitHintOff = true; NSApp.terminate(nil) }
                    Button(t("Cancel"), role: .cancel) {}
                } message: {
                    Text(t("Back with ⌘+Space → Tickerbird (or Launchpad, Finder → Applications)."))
                }
            }
            .padding(20)
        }
        .scrollIndicators(.never)
        .onChange(of: store.language) { sources = NewsSources.enabled }
    }

    /// Werte für die Menüleiste zum An-/Abhaken
    private var menuBarPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
                Toggle(t("Icon only"), isOn: Binding(get: { store.menuBarSymbols.isEmpty },
                                                     set: { if $0 { store.menuBarSymbols = [] } }))
                Divider()
                ForEach(store.favorites + store.indices.filter { i in !store.favorites.contains { $0.symbol == i.symbol } }) { it in
                    Toggle(it.name, isOn: Binding(
                        get: { store.menuBarSymbols.contains(it.symbol) },
                        set: { _ in store.toggleMenuBar(it.symbol) }))
                }
            }
            .toggleStyle(.checkbox).font(.callout)
            .padding(12)
            .frame(width: 230, alignment: .leading)
    }

    private func addPortfolio() {
        let name = newPortfolio.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        store.addPortfolio(name)
        newPortfolio = ""
    }

    private func exportBackup() {
        guard let data = store.exportData() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Tickerbird-Backup.json"
        panel.allowedContentTypes = [.json]
        NSApp.activate()
        if panel.runModal() == .OK, let url = panel.url {
            backupMessage = (try? data.write(to: url)) != nil ? t("Exported.") : t("Export failed.")
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        NSApp.activate()
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            backupMessage = store.importData(data) ? t("Imported.") : t("This file is not a Tickerbird backup.")
        }
    }

    private func row<C: View>(_ label: String, @ViewBuilder control: () -> C) -> some View {
        HStack {
            Text(label).font(.body)
            Spacer()
            control()
        }
    }
}

/// Umbrechende Auswahl-Chips
struct FlowChips: View {
    let items: [(String, String)]
    let toggle: (String, String) -> Void
    let isOn: (String) -> Bool

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.0) { sym, name in
                let on = isOn(sym)
                Button { toggle(sym, name) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: on ? "checkmark" : "plus").font(.system(size: 9, weight: .bold))
                        Text(name).font(.subheadline.weight(.medium))
                    }
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(on ? Color.accentColor.opacity(0.85) : Color(nsColor: .secondarySystemFill)))
                    .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
