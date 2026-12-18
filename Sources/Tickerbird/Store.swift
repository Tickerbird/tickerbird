import Foundation
import SwiftUI
import ServiceManagement
import UserNotifications

/// Kategorie in der unteren Leiste
enum BarKind: String, CaseIterable, Identifiable {
    case index = "Indices", fx = "Currencies", crypto = "Crypto", commodity = "Commodities"
    var id: String { rawValue }

    static func of(_ symbol: String) -> BarKind {
        if symbol.hasSuffix("=X") { return .fx }
        if symbol.hasSuffix("=F") { return .commodity }
        if symbol.hasSuffix("-USD") || symbol.hasSuffix("-EUR") { return .crypto }
        return .index
    }

    /// Passt ein Suchtreffer (Yahoo quoteType) in diese Kategorie?
    func accepts(type: String) -> Bool {
        switch self {
        case .fx: return type == "CURRENCY"
        case .crypto: return type == "CRYPTOCURRENCY"
        case .commodity: return type == "FUTURE"
        case .index: return ["INDEX", "ETF", "EQUITY", "MUTUALFUND"].contains(type)
        }
    }
}

struct Position: Codable, Hashable {
    var shares: Double
    var buyPrice: Double?
}

struct Portfolio: Codable, Identifiable, Hashable {
    var id: String
    var name: String
}

struct PriceAlert: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable { case above, below, move }
    var id = UUID()
    var symbol: String
    var name: String
    var kind: Kind
    var value: Double
    var active = true
}

struct Dividend {
    var rate: Double?        // je Aktie und Jahr, Handelswährung
    var yield: Double?
    var exDate: Date?
}

struct Item: Codable, Identifiable, Hashable {
    var id: String { symbol }
    var symbol: String
    var name: String
    var favorite: Bool = true
    var pinned: Bool = false
    var positions: [String: Position] = [:]

    init(symbol: String, name: String, favorite: Bool = true) {
        self.symbol = symbol; self.name = name; self.favorite = favorite
    }

    private enum Keys: String, CodingKey { case symbol, name, favorite, pinned, positions, shares, buyPrice }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: Keys.self)
        symbol = try c.decode(String.self, forKey: .symbol)
        name = try c.decode(String.self, forKey: .name)
        favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite) ?? true
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        positions = try c.decodeIfPresent([String: Position].self, forKey: .positions) ?? [:]
        // ältere Versionen: eine Stückzahl ohne Depot
        if positions.isEmpty, let s = try c.decodeIfPresent(Double.self, forKey: .shares), s > 0 {
            positions["main"] = Position(shares: s, buyPrice: try c.decodeIfPresent(Double.self, forKey: .buyPrice))
        }
    }

    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: Keys.self)
        try c.encode(symbol, forKey: .symbol)
        try c.encode(name, forKey: .name)
        try c.encode(favorite, forKey: .favorite)
        try c.encode(pinned, forKey: .pinned)
        try c.encode(positions, forKey: .positions)
    }

    var held: Bool { positions.values.contains { $0.shares > 0 } }
}

/// Wert, der im Seitenpanel geöffnet wird
struct DetailRef: Codable, Hashable {
    var symbol: String
    var name: String
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    static let mainPortfolio = "main"
    static let allPortfolios = "all"

    /// Standard: nur das Wichtigste aus jeder Kategorie
    static let defaultIndices: [(String, String)] = [
        ("^GSPC", "S&P 500"), ("^NDX", "Nasdaq 100"), ("^DJI", "Dow Jones"), ("^GDAXI", "DAX"),
        ("URTH", "MSCI World"), ("EURUSD=X", "EUR/USD"), ("GC=F", "Gold"), ("BTC-USD", "Bitcoin"),
    ]

    /// Auswahl zum Zusammenbauen der Leiste
    static let catalog: [(String, String)] = [
        ("^GSPC", "S&P 500"), ("^NDX", "Nasdaq 100"), ("^IXIC", "Nasdaq Composite"), ("^DJI", "Dow Jones"),
        ("^RUT", "Russell 2000"), ("^VIX", "VIX"), ("URTH", "MSCI World"), ("^GDAXI", "DAX"), ("^MDAXI", "MDAX"),
        ("^TECDAX", "TecDAX"), ("^STOXX50E", "Euro Stoxx 50"), ("^FTSE", "FTSE 100"), ("^FCHI", "CAC 40"),
        ("^SSMI", "SMI"), ("^ATX", "ATX"), ("^N225", "Nikkei 225"), ("^HSI", "Hang Seng"), ("000001.SS", "Shanghai"),
        ("EURUSD=X", "EUR/USD"), ("GBPUSD=X", "GBP/USD"), ("USDJPY=X", "USD/JPY"), ("USDCHF=X", "USD/CHF"),
        ("EURCHF=X", "EUR/CHF"), ("EURGBP=X", "EUR/GBP"),
        ("BTC-USD", "Bitcoin"), ("ETH-USD", "Ethereum"), ("SOL-USD", "Solana"), ("XRP-USD", "XRP"),
        ("GC=F", "Gold"), ("SI=F", "Silver"), ("BZ=F", "Brent"), ("CL=F", "WTI Oil"), ("NG=F", "Natural Gas"),
        ("HG=F", "Copper"),
    ]
    static let currencies = ["USD", "EUR", "CHF", "GBP", "JPY", "CAD", "AUD"]

    private let defaults = UserDefaults.standard

    @Published var items: [Item] { didSet { saveJSON(items, "items") } }
    @Published var indices: [Item] { didSet { saveJSON(indices, "bar") } }
    @Published var portfolios: [Portfolio] { didSet { saveJSON(portfolios, "portfolios") } }
    @Published var activePortfolio: String { didSet { defaults.set(activePortfolio, forKey: "activePortfolio") } }
    @Published var alerts: [PriceAlert] { didSet { saveJSON(alerts, "alerts") } }
    @Published var appearance: String { didSet { defaults.set(appearance, forKey: "appearance"); applyAppearance() } }
    @Published var refreshInterval: Double { didSet { defaults.set(refreshInterval, forKey: "interval"); startTimer() } }
    @Published var menuBarSymbols: [String] { didSet { defaults.set(menuBarSymbols, forKey: "menuBarSymbols") } }
    @Published var hotkeyEnabled: Bool { didSet { defaults.set(hotkeyEnabled, forKey: "hotkey"); HotKey.shared.setEnabled(hotkeyEnabled) } }
    @Published var language: String { didSet { L.lang = language; defaults.set(language, forKey: "lang") } }
    /// Bevorzugter Börsenplatz (Import per ISIN, Reihenfolge der Suchtreffer). Standard: USA
    @Published var market: String { didSet { defaults.set(market, forKey: "market") } }
    /// Im Depot ausgeblendete Symbole: nicht in Liste und Summen
    @Published var hidden: Set<String> { didSet { defaults.set(Array(hidden), forKey: "hidden") } }

    static let markets: [(code: String, suffixes: [String])] = [
        ("US", [""]), ("DE", [".DE", ".F"]), ("GB", [".L"]), ("FR", [".PA"]), ("NL", [".AS"]),
        ("IT", [".MI"]), ("ES", [".MC"]), ("CH", [".SW"]), ("AT", [".VI"]), ("CA", [".TO"]), ("JP", [".T"]),
    ]

    /// Liegt ein Suchtreffer am bevorzugten Börsenplatz? (USA: Symbol ohne Börsenendung, kein OTC)
    func inMarket(_ r: SearchResult) -> Bool {
        let suffixes = Self.markets.first { $0.code == market }?.suffixes ?? [""]
        if suffixes == [""] { return !r.symbol.contains(".") && !r.exchange.contains("OTC") }
        return suffixes.contains { r.symbol.hasSuffix($0) }
    }

    @Published var displayCurrency: String {
        didSet { defaults.set(displayCurrency, forKey: "currency"); Task { await ensureRate(displayCurrency) } }
    }
    @Published var brokerID: String { didSet { defaults.set(brokerID, forKey: "broker") } }
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    @Published var lastDetail: DetailRef?

    @Published var quotes: [String: Quote] = [:]
    /// Werte, für die die Datenquelle keinen Kurs hat (statt Ladeanzeige ein Hinweis)
    @Published var noQuote: Set<String> = []
    /// Selbst eingetragene Kurse für Werte ohne Datenquelle
    @Published var manualQuotes: [String: ManualQuote] { didSet { saveJSON(manualQuotes, "manualQuotes") } }
    /// Zeile, deren Kurs-Eingabe offen ist
    @Published var manualEdit: String?
    @Published var dividends: [String: Dividend] = [:]
    @Published var fx: [String: Double] = ["EUR": 1]   // Einheiten Währung pro 1 EUR
    @Published var results: [SearchResult] = []
    @Published var searching = false
    @Published var loading = false
    @Published var lastUpdate: Date?
    @Published var dataIssue: MarketError?
    @Published var importMessage: String?

    // Zwischenspeicher fürs Seitenpanel (nicht @Published, damit nichts neu zeichnet)
    var historyCache: [String: (date: Date, value: History)] = [:]
    var summaryCache: [String: (date: Date, value: [String: Any])] = [:]
    var longCache: [String: (date: Date, value: [PricePoint])] = [:]

    private var timer: Timer?
    private var searchTask: Task<Void, Never>?

    static let defaultFavorites: [(String, String)] = [
        ("AAPL", "Apple"), ("MSFT", "Microsoft"), ("NVDA", "NVIDIA"), ("AMZN", "Amazon"),
        ("GOOGL", "Alphabet"), ("TSLA", "Tesla"),
        ("EUNL.DE", "iShares Core MSCI World ETF"), ("VOO", "Vanguard S&P 500 ETF"),
        ("BTC-USD", "Bitcoin"), ("ETH-USD", "Ethereum"),
    ]

    init() {
        let ud = UserDefaults.standard
        func load<T: Decodable>(_ key: String, _ type: T.Type) -> T? {
            ud.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        }
        // Erster Start: bekannteste Werte als Favoriten; danach gilt der gespeicherte Stand
        // Erster Start: leer, der Nutzer wählt aus Store.defaultFavorites; danach gilt der gespeicherte Stand
        if ud.data(forKey: "items") != nil && ud.object(forKey: "starterDone") == nil { ud.set(true, forKey: "starterDone") }
        if ud.data(forKey: "items") != nil && ud.object(forKey: "introDone") == nil { ud.set(true, forKey: "introDone") }
        items = load("items", [Item].self) ?? []
        indices = load("bar", [Item].self) ?? Self.defaultIndices.map { Item(symbol: $0.0, name: $0.1) }
        portfolios = load("portfolios", [Portfolio].self) ?? [Portfolio(id: Self.mainPortfolio, name: "Main")]
        alerts = load("alerts", [PriceAlert].self) ?? []
        manualQuotes = load("manualQuotes", [String: ManualQuote].self) ?? [:]
        activePortfolio = ud.string(forKey: "activePortfolio") ?? Self.allPortfolios
        appearance = ud.string(forKey: "appearance") ?? "dark"
        refreshInterval = ud.object(forKey: "interval") as? Double ?? 30
        menuBarSymbols = ud.stringArray(forKey: "menuBarSymbols") ?? []
        hotkeyEnabled = ud.object(forKey: "hotkey") as? Bool ?? true
        language = ud.string(forKey: "lang") ?? "en"
        displayCurrency = ud.string(forKey: "currency") ?? "USD"
        market = ud.string(forKey: "market") ?? "US"
        hidden = Set(ud.stringArray(forKey: "hidden") ?? [])
        brokerID = ud.string(forKey: "broker") ?? Broker.all[0].id
        L.lang = language
        applyAppearance()
        HotKey.shared.setEnabled(hotkeyEnabled)
        // Beim ersten Start automatisch beim Mac-Start öffnen (in den Einstellungen abschaltbar)
        // Standard: an. Bei jedem Start neu eintragen, damit der Pfad nach Updates stimmt.
        if ud.object(forKey: "wantsLogin") as? Bool ?? true { _ = setLaunchAtLogin(true) }
        Task { await refresh() }
        startTimer()
    }

    private func saveJSON<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    var broker: Broker { Broker.all.first { $0.id == brokerID } ?? Broker.all[0] }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func applyAppearance() {
        switch appearance {
        case "light": NSApp?.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp?.appearance = NSAppearance(named: .darkAqua)
        default: NSApp?.appearance = nil
        }
    }

    func setLaunchAtLogin(_ on: Bool) -> String? {
        defaults.set(on, forKey: "wantsLogin")
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            return nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            return error.localizedDescription
        }
    }

    /// Kurztext für die Menüleiste, z. B. "Apple 189.20 +1.2%  ·  DAX 24,100 −0.3%"
    var menuBarText: String? {
        let parts: [String] = menuBarSymbols.compactMap { sym in
            guard let q = quotes[sym] else { return nil }
            let name = (items + indices).first { $0.symbol == sym }?.name ?? sym
            let short = name.count > 12 ? sym : name
            return "\(short) \(Fmt.number(q.price)) \(Fmt.percent(q.changePercent))"
        }
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }

    func toggleMenuBar(_ symbol: String) {
        if menuBarSymbols.contains(symbol) { menuBarSymbols.removeAll { $0 == symbol } }
        else { menuBarSymbols.append(symbol); fetchQuote(symbol) }
    }

    // MARK: Laden

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        var symbols = Set(items.map(\.symbol) + indices.map(\.symbol) + alerts.filter(\.active).map(\.symbol))
        symbols.formUnion(menuBarSymbols)
        symbols.formUnion(manualQuotes.values.compactMap(\.ref))
        let (fetched, missing) = await withTaskGroup(of: (String, Quote?, Bool).self) { group in
            for s in symbols {
                group.addTask {
                    do { return (s, try await Market.quote(s), false) }
                    catch MarketError.unsupported { return (s, nil, true) }
                    catch { return (s, nil, false) }
                }
            }
            var out: [String: Quote] = [:], none: Set<String> = []
            for await (s, q, unsupported) in group {
                if let q { out[s] = q } else if unsupported { none.insert(s) }
            }
            return (out, none)
        }
        quotes.merge(fetched) { _, new in new }
        for s in missing where manualQuotes[s] != nil {
            if let q = await estimate(s) { quotes[s] = q }
        }
        noQuote = missing.filter { quotes[$0] == nil }

        var needed = Set(items.compactMap { fetched[$0.symbol]?.currency })
        needed.insert(displayCurrency)
        for c in needed { await ensureRate(c, force: true) }
        lastUpdate = Date()
        dataIssue = Market.issue.get()
        checkAlerts()
        await loadDividends()
    }

    // MARK: Selbst eingetragener Kurs

    /// Referenz-Vorschlag aus dem Namen
    static func suggestedRef(_ name: String) -> String? {
        let n = name.lowercased()
        if n.contains("gold") { return "GC=F" }
        if n.contains("silber") || n.contains("silver") { return "SI=F" }
        if n.contains("600") { return "^STOXX" }
        if n.contains("world") { return "URTH" }
        if n.contains("s&p 500") || n.contains("s&p500") { return "^GSPC" }
        if n.contains("dax") { return "^GDAXI" }
        return nil
    }

    /// Kurs eintragen; mit Referenz wird er mit deren Entwicklung fortgeschrieben
    /// false = Referenz hat keinen Kurs (nichts gespeichert)
    @discardableResult
    func setManual(_ symbol: String, price: Double, ref: String?, refName: String? = nil) async -> Bool {
        let cur = SymbolInfo.currency(symbol)
        var refPrice: Double?
        if let ref {
            var rq = quotes[ref]
            if rq == nil { rq = try? await Market.quote(ref); if let rq { quotes[ref] = rq } }
            if let rq { refPrice = await ECB.convert(rq.price, rq.currency, cur) }
            if refPrice == nil { return false }
        }
        manualQuotes[symbol] = ManualQuote(price: price, currency: cur, date: Date(),
                                           ref: ref, refPrice: refPrice, refName: refName)
        if let q = await estimate(symbol) { quotes[symbol] = q; noQuote.remove(symbol) }
        await ensureRate(cur)
        return true
    }

    func removeManual(_ symbol: String) {
        manualQuotes[symbol] = nil
        if quotes[symbol]?.estimated == true { quotes[symbol] = nil; noQuote.insert(symbol) }
    }

    private func estimate(_ s: String) async -> Quote? {
        guard let m = manualQuotes[s] else { return nil }
        var price = m.price, prev = m.price
        if let ref = m.ref, let base = m.refPrice, base > 0, let rq = quotes[ref],
           let now = await ECB.convert(rq.price, rq.currency, m.currency),
           let before = await ECB.convert(rq.previousClose, rq.currency, m.currency) {
            price = m.price * now / base
            prev = m.price * before / base
        }
        var q = Quote(price: price, previousClose: prev, currency: m.currency,
                      name: items.first { $0.symbol == s }?.name, closes: [], state: .closed, type: SymbolInfo.type(s))
        q.estimated = true
        return q
    }

    /// Dividenden einmal je Wert laden (ändern sich selten)
    private func loadDividends() async {
        for it in items where it.held && dividends[it.symbol] == nil {
            guard let s = try? await Market.summary(it.symbol) else { continue }
            func raw(_ m: String, _ k: String) -> Double? {
                ((s[m] as? [String: Any])?[k] as? [String: Any])?["raw"] as? Double
            }
            let ex = raw("summaryDetail", "exDividendDate").map { Date(timeIntervalSince1970: $0) }
            dividends[it.symbol] = Dividend(rate: raw("summaryDetail", "dividendRate") ?? raw("summaryDetail", "trailingAnnualDividendRate"),
                                            yield: raw("summaryDetail", "dividendYield") ?? raw("summaryDetail", "yield"),
                                            exDate: ex)
        }
    }

    // MARK: Währungen

    private func rate(_ c: String) -> Double? {
        if c == "EUR" { return 1 }
        if c == "GBp" { return fx["GBP"].map { $0 * 100 } }
        if c == "ILA" { return fx["ILS"].map { $0 * 100 } }
        return fx[c.uppercased()]
    }

    func ensureRate(_ c: String, force: Bool = false) async {
        var code = c
        if c == "GBp" { code = "GBP" } else if c == "ILA" { code = "ILS" }
        code = code.uppercased()
        guard !code.isEmpty, code != "EUR", force || fx[code] == nil else { return }
        if let r = await ECB.rate(code) { fx[code] = r }                       // EZB-Referenzkurs (frei)
        else if let q = try? await Market.quote("EUR\(code)=X") { fx[code] = q.price }
    }

    /// Wert in Anzeigewährung (nil, wenn Kurs fehlt)
    func toDisplay(_ value: Double, _ currency: String) -> Double? {
        guard let rf = rate(currency), let rt = rate(displayCurrency) else { return nil }
        return value / rf * rt
    }

    func convert(_ amount: Double, from: String, to: String) async -> Double? {
        if from == to { return amount }
        await ensureRate(from)
        await ensureRate(to)
        guard let rf = rate(from), let rt = rate(to) else { return nil }
        return amount / rf * rt
    }

    // MARK: Suche

    func search(_ text: String) {
        searchTask?.cancel()
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { results = []; searching = false; return }
        searching = true
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            let r = (try? await Market.search(t)) ?? []
            guard !Task.isCancelled else { return }
            results = r.filter(inMarket) + r.filter { !inMarket($0) }   // bevorzugter Börsenplatz zuerst
            searching = false
        }
    }

    // MARK: Liste bearbeiten

    private func fetchQuote(_ symbol: String) {
        Task {
            if let q = try? await Market.quote(symbol) {
                quotes[symbol] = q
                await ensureRate(q.currency)
            }
        }
    }

    func addToBar(_ symbol: String, _ name: String) {
        guard !indices.contains(where: { $0.symbol == symbol }) else { return }
        indices.append(Item(symbol: symbol, name: name))
        fetchQuote(symbol)
    }

    func inBar(_ symbol: String) -> Bool { indices.contains { $0.symbol == symbol } }
    func removeIndex(_ symbol: String) { indices.removeAll { $0.symbol == symbol } }
    func resetIndices() { indices = Self.defaultIndices.map { Item(symbol: $0.0, name: $0.1) } }
    func remove(_ item: Item) { items.removeAll { $0.symbol == item.symbol } }

    /// Speichert oder legt an; Einträge ohne Favorit und ohne Position fliegen raus
    func update(_ item: Item) {
        if let i = items.firstIndex(where: { $0.symbol == item.symbol }) {
            if !item.favorite && !item.held { items.remove(at: i) } else { items[i] = item }
        } else if item.favorite || item.held {
            items.append(item)
            fetchQuote(item.symbol)
        }
    }

    func item(for ref: DetailRef) -> Item {
        items.first { $0.symbol == ref.symbol } ?? Item(symbol: ref.symbol, name: ref.name, favorite: false)
    }

    func togglePin(_ item: Item) {
        var it = items.first { $0.symbol == item.symbol } ?? item
        it.pinned.toggle()
        if it.pinned && !it.favorite && !it.held { it.favorite = true }
        update(it)
    }

    private func ordered(_ list: [Item]) -> [Item] { list.filter(\.pinned) + list.filter { !$0.pinned } }

    var favorites: [Item] { ordered(items.filter(\.favorite)) }

    func isFavorite(_ symbol: String) -> Bool { items.contains { $0.symbol == symbol && $0.favorite } }

    func toggleFavorite(_ symbol: String, _ name: String) {
        var it = items.first { $0.symbol == symbol } ?? Item(symbol: symbol, name: name, favorite: false)
        it.favorite.toggle()
        update(it)
        if it.favorite, quotes[symbol] == nil { Task { await refresh() } }
    }
    var holdings: [Item] { ordered(items.filter { (position($0)?.shares ?? 0) > 0 }) }
    var visibleHoldings: [Item] { holdings.filter { !hidden.contains($0.symbol) } }
    func toggleHidden(_ item: Item) {
        if hidden.contains(item.symbol) { hidden.remove(item.symbol) } else { hidden.insert(item.symbol) }
    }

    /// Verschiebt `symbol` an Einfügeposition `k` (0...count) der angezeigten Liste
    func moveItem(_ symbol: String, toInsertion k: Int, in shown: [Item]) {
        guard let i = shown.firstIndex(where: { $0.symbol == symbol }), k != i, k != i + 1 else { return }
        var list = shown
        list.move(fromOffsets: IndexSet(integer: i), toOffset: k)
        let newPos = k > i ? k - 1 : k
        let pinnedOthers = shown.filter { $0.pinned && $0.symbol != symbol }.count
        if newPos < pinnedOthers { list[newPos].pinned = true } else if newPos > pinnedOthers { list[newPos].pinned = false }
        let set = Set(list.map(\.symbol))
        items = list.map { l in var it = items.first { $0.symbol == l.symbol } ?? l; it.pinned = l.pinned; return it }
              + items.filter { !set.contains($0.symbol) }
    }

    /// Verschiebt in einer (ggf. gefilterten) Ansicht der Leiste
    func moveIndex(_ symbol: String, toInsertion k: Int, in shown: [Item]) {
        guard let i = shown.firstIndex(where: { $0.symbol == symbol }), k != i, k != i + 1 else { return }
        var list = shown
        list.move(fromOffsets: IndexSet(integer: i), toOffset: k)
        let slots = indices.indices.filter { idx in shown.contains { $0.symbol == indices[idx].symbol } }
        var all = indices
        for (j, slot) in slots.enumerated() where j < list.count { all[slot] = list[j] }
        indices = all
    }

    // MARK: Depots

    var activePortfolioName: String {
        activePortfolio == Self.allPortfolios ? t("All portfolios")
            : portfolios.first { $0.id == activePortfolio }?.name ?? t("All portfolios")
    }

    /// Position im gewählten Depot; bei „Alle“ zusammengefasst (Ø Kaufkurs gewichtet)
    func position(_ item: Item, in pid: String? = nil) -> Position? {
        let id = pid ?? activePortfolio
        if id != Self.allPortfolios { return item.positions[id].flatMap { $0.shares > 0 ? $0 : nil } }
        let ps = item.positions.values.filter { $0.shares > 0 }
        guard !ps.isEmpty else { return nil }
        let shares = ps.reduce(0) { $0 + $1.shares }
        let buy: Double? = ps.allSatisfy { $0.buyPrice != nil }
            ? ps.reduce(0) { $0 + $1.shares * ($1.buyPrice ?? 0) } / shares : nil
        return Position(shares: shares, buyPrice: buy)
    }

    func setPosition(_ ref: DetailRef, portfolio pid: String, _ pos: Position?) {
        var it = item(for: ref)
        if let pos, pos.shares > 0 { it.positions[pid] = pos } else { it.positions[pid] = nil }
        update(it)
        Task { await loadDividends() }
    }

    func addPortfolio(_ name: String) {
        let p = Portfolio(id: UUID().uuidString, name: name)
        portfolios.append(p)
        activePortfolio = p.id
    }

    func renamePortfolio(_ id: String, _ name: String) {
        if let i = portfolios.firstIndex(where: { $0.id == id }) { portfolios[i].name = name }
    }

    /// Depot löschen; ist es das einzige, werden nur seine Positionen entfernt
    func deletePortfolio(_ id: String) {
        guard portfolios.count > 1 else {
            items = items.compactMap { var it = $0; it.positions[id] = nil; return (!it.favorite && !it.held) ? nil : it }
            return
        }
        portfolios.removeAll { $0.id == id }
        items = items.compactMap { var it = $0; it.positions[id] = nil; return (!it.favorite && !it.held) ? nil : it }
        if activePortfolio == id { activePortfolio = Self.allPortfolios }
    }

    // MARK: Depot-Summen in Anzeigewährung

    private func sum(_ f: (Position, Quote, Item) -> Double?) -> Double {
        visibleHoldings.reduce(0) { acc, i in
            guard let p = position(i), let q = quotes[i.symbol], let v = f(p, q, i) else { return acc }
            return acc + v
        }
    }

    var depotValue: Double { sum { p, q, _ in self.toDisplay(q.price * p.shares, q.currency) } }
    var depotDayChange: Double { sum { p, q, _ in self.toDisplay(q.change * p.shares, q.currency) } }
    var depotTotalGain: Double? {
        guard visibleHoldings.contains(where: { position($0)?.buyPrice != nil }) else { return nil }
        return sum { p, q, _ in p.buyPrice.flatMap { self.toDisplay((q.price - $0) * p.shares, q.currency) } }
    }
    /// Einstandswert der Positionen mit Kaufkurs (Anzeigewährung)
    var depotCost: Double { sum { p, q, _ in p.buyPrice.flatMap { self.toDisplay($0 * p.shares, q.currency) } } }

    var depotDividends: Double? {
        let v = sum { p, q, i in self.dividends[i.symbol]?.rate.flatMap { self.toDisplay($0 * p.shares, q.currency) } }
        return v > 0 ? v : nil
    }

    // MARK: Kursalarme

    func addAlert(_ a: PriceAlert) {
        alerts.append(a)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        fetchQuote(a.symbol)
    }

    func removeAlert(_ id: UUID) { alerts.removeAll { $0.id == id } }

    func alerts(for symbol: String) -> [PriceAlert] { alerts.filter { $0.symbol == symbol } }

    func hasAlert(_ symbol: String) -> Bool { alerts.contains { $0.symbol == symbol && $0.active } }

    /// Glocke wie in der Website-Demo: an = ±3 % am Tag oder Kurs über Preis × 1,05; aus = alle Alarme des Werts weg
    func toggleDefaultAlert(_ symbol: String, name: String) {
        if hasAlert(symbol) { alerts.removeAll { $0.symbol == symbol }; return }
        alerts.removeAll { $0.symbol == symbol }   // ausgelöste alte Alarme ersetzen
        addAlert(PriceAlert(symbol: symbol, name: name, kind: .move, value: 3))
        if let p = quotes[symbol]?.price, p > 0 {
            addAlert(PriceAlert(symbol: symbol, name: name, kind: .above, value: (p * 1.05 * 100).rounded() / 100))
        }
    }

    private func checkAlerts() {
        for (i, a) in alerts.enumerated() where a.active {
            guard let q = quotes[a.symbol] else { continue }
            let hit: Bool
            switch a.kind {
            case .above: hit = q.price >= a.value
            case .below: hit = q.price <= a.value
            case .move: hit = abs(q.changePercent) >= a.value
            }
            guard hit else { continue }
            alerts[i].active = false   // einmalig auslösen
            let content = UNMutableNotificationContent()
            content.title = "\(a.name): \(Fmt.price(q.price, q.currency))"
            switch a.kind {
            case .above: content.body = t("Price rose above") + " " + Fmt.price(a.value, q.currency)
            case .below: content.body = t("Price fell below") + " " + Fmt.price(a.value, q.currency)
            case .move: content.body = t("Moved today") + " " + Fmt.percent(q.changePercent)
            }
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: a.id.uuidString, content: content, trigger: nil))
        }
    }

    // MARK: Sicherung

    struct Backup: Codable {
        var items: [Item]
        var bar: [Item]
        var portfolios: [Portfolio]
        var alerts: [PriceAlert]
        // optional: older backups do not have these fields
        var hidden: [String]?
        var manualQuotes: [String: ManualQuote]?
        var menuBar: [String]?
    }

    func exportData() -> Data? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? enc.encode(Backup(items: items, bar: indices, portfolios: portfolios, alerts: alerts,
                                       hidden: Array(hidden), manualQuotes: manualQuotes, menuBar: menuBarSymbols))
    }

    func importData(_ data: Data) -> Bool {
        guard let b = try? JSONDecoder().decode(Backup.self, from: data) else { return false }
        items = b.items
        indices = b.bar
        portfolios = b.portfolios.isEmpty ? [Portfolio(id: Self.mainPortfolio, name: "Main")] : b.portfolios
        alerts = b.alerts
        if let h = b.hidden { hidden = Set(h) }
        if let m = b.manualQuotes { manualQuotes = m }
        if let m = b.menuBar { menuBarSymbols = m }
        activePortfolio = Self.allPortfolios
        Task { await refresh() }
        return true
    }
}

struct ManualQuote: Codable {
    var price: Double
    var currency: String
    var date: Date
    var ref: String?
    var refPrice: Double?
    /// Name einer frei gewählten Referenz
    var refName: String? = nil

    static let refs: [(symbol: String?, name: String)] = [
        (nil, "None (fixed price)"), ("GC=F", "Gold"), ("SI=F", "Silver"), ("^STOXX", "STOXX Europe 600"),
        ("^GSPC", "S&P 500"), ("^GDAXI", "DAX"), ("URTH", "MSCI World"),
    ]
}
