import SwiftUI
import UserNotifications
import AppKit

// MARK: Börsennachrichten (Google News RSS: gratis, ohne Schlüssel, in der App-Sprache)

struct NewsItem: Identifiable, Hashable {
    var id: String { link }
    var title: String
    var source: String
    var link: String
    var date: Date
    var symbol: String?      // zu welchem eigenen Wert (nil = Markt allgemein)
    var topic: NewsTopic
    var rank = 0             // Platz in Googles Trefferliste (Relevanz)
}

/// Bekannte Börsen-/Wirtschaftsquellen je Land. Standard: die des Landes der App-Sprache.
enum NewsSources {
    struct Country { let code: String, hl: String, ceid: String, sources: [(name: String, domain: String)] }
    static let catalog: [Country] = [
        Country(code: "US", hl: "en-US", ceid: "US:en", sources: [("Reuters", "reuters.com"), ("Bloomberg", "bloomberg.com"), ("CNBC", "cnbc.com"),
            ("The Wall Street Journal", "wsj.com"), ("MarketWatch", "marketwatch.com"), ("Barron's", "barrons.com"), ("Yahoo Finance", "finance.yahoo.com"),
            ("Investopedia", "investopedia.com")]),
        Country(code: "GB", hl: "en-GB", ceid: "GB:en", sources: [("Financial Times", "ft.com"), ("Reuters", "reuters.com"), ("The Guardian", "theguardian.com"),
            ("The Telegraph", "telegraph.co.uk"), ("This is Money", "thisismoney.co.uk"), ("City A.M.", "cityam.com")]),
        Country(code: "DE", hl: "de", ceid: "DE:de", sources: [("Handelsblatt", "handelsblatt.com"), ("FAZ", "faz.net"), ("Börse Online", "boerse-online.de"),
            ("Der Aktionär", "deraktionaer.de"), ("finanzen.net", "finanzen.net"), ("WirtschaftsWoche", "wiwo.de"), ("manager magazin", "manager-magazin.de"),
            ("Börsen-Zeitung", "boersen-zeitung.de"), ("onvista", "onvista.de"), ("Capital", "capital.de")]),
        Country(code: "FR", hl: "fr", ceid: "FR:fr", sources: [("Les Echos", "lesechos.fr"), ("Le Figaro Bourse", "lefigaro.fr"), ("Boursorama", "boursorama.com"),
            ("Zonebourse", "zonebourse.com"), ("BFM Bourse", "tradingsat.com"), ("Investir", "investir.lesechos.fr")]),
        Country(code: "ES", hl: "es", ceid: "ES:es", sources: [("Expansión", "expansion.com"), ("Cinco Días", "cincodias.elpais.com"),
            ("elEconomista", "eleconomista.es"), ("Bolsamanía", "bolsamania.com"), ("Investing.com España", "es.investing.com")]),
        Country(code: "IT", hl: "it", ceid: "IT:it", sources: [("Il Sole 24 Ore", "ilsole24ore.com"), ("Milano Finanza", "milanofinanza.it"),
            ("Borsa Italiana", "borsaitaliana.it"), ("Soldionline", "soldionline.it"), ("Teleborsa", "teleborsa.it")]),
        Country(code: "BR", hl: "pt-BR", ceid: "BR:pt-419", sources: [("Valor Econômico", "valor.globo.com"), ("InfoMoney", "infomoney.com.br"),
            ("Exame", "exame.com"), ("Money Times", "moneytimes.com.br"), ("Estadão E-Investidor", "einvestidor.estadao.com.br")]),
        Country(code: "NL", hl: "nl", ceid: "NL:nl", sources: [("Het Financieele Dagblad", "fd.nl"), ("IEX", "iex.nl"), ("BNR", "bnr.nl"),
            ("Beursduivel", "beursduivel.be"), ("DFT", "dft.nl")]),
        Country(code: "PL", hl: "pl", ceid: "PL:pl", sources: [("Bankier.pl", "bankier.pl"), ("Puls Biznesu", "pb.pl"), ("Parkiet", "parkiet.com"),
            ("Money.pl", "money.pl"), ("Business Insider Polska", "businessinsider.com.pl")]),
        Country(code: "TR", hl: "tr", ceid: "TR:tr", sources: [("Bloomberg HT", "bloomberght.com"), ("Dünya", "dunya.com"), ("Ekonomim", "ekonomim.com"),
            ("Para Analiz", "paraanaliz.com"), ("Foreks", "foreks.com")]),
        Country(code: "RU", hl: "ru", ceid: "RU:ru", sources: [("РБК", "rbc.ru"), ("Коммерсантъ", "kommersant.ru"), ("Ведомости", "vedomosti.ru"),
            ("Интерфакс", "interfax.ru"), ("Smart-Lab", "smart-lab.ru")]),
        Country(code: "UA", hl: "uk", ceid: "UA:uk", sources: [("Економічна правда", "epravda.com.ua"), ("Forbes Україна", "forbes.ua"),
            ("Мінфін", "minfin.com.ua"), ("LIGA.net", "liga.net"), ("Interfax-Україна", "interfax.com.ua")]),
        Country(code: "CN", hl: "zh-CN", ceid: "CN:zh-Hans", sources: [("新浪财经", "finance.sina.com.cn"), ("东方财富", "eastmoney.com"),
            ("财新", "caixin.com"), ("第一财经", "yicai.com"), ("证券时报", "stcn.com")]),
        Country(code: "JP", hl: "ja", ceid: "JP:ja", sources: [("日本経済新聞", "nikkei.com"), ("ロイター", "jp.reuters.com"), ("Bloomberg", "bloomberg.co.jp"),
            ("株探", "kabutan.jp"), ("みんかぶ", "minkabu.jp")]),
        Country(code: "KR", hl: "ko", ceid: "KR:ko", sources: [("한국경제", "hankyung.com"), ("매일경제", "mk.co.kr"), ("머니투데이", "mt.co.kr"),
            ("연합인포맥스", "einfomax.co.kr"), ("이데일리", "edaily.co.kr")]),
        Country(code: "SA", hl: "ar", ceid: "SA:ar", sources: [("أرقام", "argaam.com"), ("الشرق بلومبرغ", "asharqbusiness.com"),
            ("العربية Business", "alarabiya.net"), ("CNBC عربية", "cnbcarabia.com"), ("الاقتصادية", "aleqt.com")]),
        Country(code: "IN", hl: "en-IN", ceid: "IN:en", sources: [("The Economic Times", "economictimes.indiatimes.com"), ("Moneycontrol", "moneycontrol.com"),
            ("Mint", "livemint.com"), ("Business Standard", "business-standard.com"), ("NDTV Profit", "ndtvprofit.com")]),
    ]

    /// Eigene RSS-Feeds der Quellen: Minuten schneller als der Umweg über Google News
    static let feeds: [String: [String]] = [
        "handelsblatt.com": ["https://www.handelsblatt.com/contentexport/feed/finanzen", "https://www.handelsblatt.com/contentexport/feed/unternehmen"],
        "deraktionaer.de": ["https://www.deraktionaer.de/aktionaer-news.rss"],
        "wiwo.de": ["https://www.wiwo.de/contentexport/feed/rss/schlagzeilen"],
        "onvista.de": ["https://www.onvista.de/news/feed/rss.xml"],
        "bloomberg.com": ["https://feeds.bloomberg.com/markets/news.rss"],
        "cnbc.com": ["https://www.cnbc.com/id/100003114/device/rss/rss.html"],
        "wsj.com": ["https://feeds.content.dowjones.io/public/rss/RSSMarketsMain"],
        "ft.com": ["https://www.ft.com/markets?format=rss"],
        "theguardian.com": ["https://www.theguardian.com/uk/business/rss"],
        "cityam.com": ["https://www.cityam.com/feed/"],
    ]

    /// Land der App-Sprache (en → US, de → DE …)
    static var homeCountry: String { L.locale.region?.identifier ?? "US" }

    /// Abgehakte Quellen (Domains); ohne eigene Wahl die des eigenen Landes
    static var enabled: [String] {
        get {
            if let s = UserDefaults.standard.string(forKey: "newsSources") { return s.split(separator: ",").map(String.init) }
            return catalog.first { $0.code == homeCountry }?.sources.map(\.domain) ?? []
        }
        set { UserDefaults.standard.set(newValue.joined(separator: ","), forKey: "newsSources") }
    }

    static func reset() { UserDefaults.standard.removeObject(forKey: "newsSources") }

    /// Ausgabe von Google News: das Land, aus dem alle gewählten Quellen stammen, sonst das der App-Sprache
    static var edition: Country? {
        let on = Set(enabled)
        let hits = catalog.filter { c in c.sources.contains { on.contains($0.domain) } }
        if hits.count == 1 { return hits[0] }
        return catalog.first { $0.code == homeCountry }
    }
}

enum NewsTopic: String, CaseIterable {
    case earnings = "Earnings", dividends = "Dividends", analysts = "Analysts", deals = "Deals", other = "Other"

    /// Grobe Einordnung per Stichwort (mehrsprachig, Kleinschreibung)
    static func classify(_ title: String) -> NewsTopic {
        let s = title.lowercased()
        let table: [(NewsTopic, [String])] = [
            (.dividends, ["dividend", "dividende", "dividendo", "dywidend", "temettü", "дивиденд", "配当", "股息", "분红", "배당", "توزيعات", "लाभांश"]),
            (.analysts, ["analyst", "kursziel", "price target", "upgrade", "downgrade", "rating", "einstufung", "kaufempfehlung",
                         "objectif de cours", "precio objetivo", "prezzo obiettivo", "koersdoel", "hedef fiyat", "аналитик", "目標株価", "评级", "목표주가"]),
            (.deals, ["übernahme", "takeover", "acquisition", "acquire", "merger", "fusion", "kauft ", "buys ", "rachat", "adquisición",
                      "acquisizione", "overname", "przejęci", "satın al", "поглощ", "買収", "收购", "인수"]),
            (.earnings, ["quartal", "quarter", "earnings", "zahlen", "umsatz", "gewinn", "revenue", "profit", "résultats", "trimestre",
                         "beneficio", "utile", "kwartaal", "kwartał", "bilanço", "выручк", "прибыл", "決算", "财报", "营收", "실적", "q1", "q2", "q3", "q4"]),
        ]
        for (topic, words) in table where words.contains(where: { s.contains($0) }) { return topic }
        return .other
    }
}

@MainActor
final class NewsStore: ObservableObject {
    static let shared = NewsStore()

    @Published private(set) var items: [NewsItem] = []
    @Published private(set) var loading = false
    @Published private(set) var failed = false
    /// Links, die beim letzten Abruf neu dazukamen (blauer Punkt)
    @Published private(set) var fresh: Set<String> = []
    private var lastKey = ""
    /// Titel, die schon einmal da waren (für Mitteilungen); nil = noch kein Abruf
    private var seen: Set<String>?
    /// Google-Treffer je Wert („“ = Markt); bleiben stehen, wenn ein Abruf scheitert (Google drosselt mit 429)
    private var cache: [String: (Date, [NewsItem])] = [:]

    /// Ort/Sprache für Google News passend zur App-Sprache
    private var region: (hl: String, gl: String, ceid: String) {
        if let c = NewsSources.edition { return (c.hl, c.code, c.ceid) }
        let loc = L.locale
        let lang = loc.language.languageCode?.identifier ?? "en"
        let country = loc.region?.identifier ?? "US"
        if lang == "zh" { return ("zh-CN", "CN", "CN:zh-Hans") }
        if lang == "pt" { return ("pt-BR", "BR", "BR:pt-419") }
        if lang == "en" { return ("en-US", "US", "US:en") }
        return (lang, country, "\(country):\(lang)")
    }

    /// Firmenname ohne Rechtsform und ohne Währung („Bitcoin USD“ → „Bitcoin“), für die Suche
    static func searchName(_ name: String) -> String {
        var n = name
        for suffix in [" USD", " EUR", " GBP", " CHF", " JPY", " CAD", " AUD", " USDT", " Inc.", " Inc", " Corporation", " Corp.", " Corp", " AG", " SE", " N.V.", " NV", " plc", " PLC", " S.A.", " SA",
                       " Ltd.", " Ltd", " Co.", " Holdings", " Holding", " Group", " & Co. KGaA", " KGaA", " Class A", " Class C"] {
            if n.hasSuffix(suffix) { n = String(n.dropLast(suffix.count)) }
        }
        return n.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
    }

    /// „(site:a OR site:b …)“ der gewählten Quellen, leer = alle Quellen
    private var sites: String {
        let d = NewsSources.enabled
        return d.isEmpty ? "" : " (" + d.map { "site:" + $0 }.joined(separator: " OR ") + ")"
    }

    /// Schlüssel für Sprache + Quellen: ändert sich eins, wird neu geladen
    private var key: String { L.lang + "|" + NewsSources.enabled.joined(separator: ",") }

    private func url(query: String?, days: Int = 7) -> URL? {
        let r = region
        var c = URLComponents(string: query == nil ? "https://news.google.com/rss/headlines/section/topic/BUSINESS"
                                                   : "https://news.google.com/rss/search")!
        var q = [URLQueryItem(name: "hl", value: r.hl), URLQueryItem(name: "gl", value: r.gl), URLQueryItem(name: "ceid", value: r.ceid)]
        if let query { q.insert(URLQueryItem(name: "q", value: "when:\(days)d " + query), at: 0)   // hinter „(site:…)“ ignoriert Google das „when:“
        }
        c.queryItems = q
        return c.url
    }

    private func fetch(query: String?, symbol: String?, days: Int = 7) async -> [NewsItem]? {
        guard let u = url(query: query, days: days) else { return nil }
        return await rows(u)?.enumerated().map { i, r in
            NewsItem(title: r.title, source: r.source, link: r.link, date: r.date, symbol: symbol, topic: .classify(r.title), rank: i)
        }
    }

    private func rows(_ u: URL) async -> [RSSParser.Row]? {
        var req = URLRequest(url: u, timeoutInterval: 15)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                     forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return RSSParser.parse(data)
    }

    /// Meldungen direkt von den gewählten Quellen; nennt der Titel einen eigenen Wert, wird er zugeordnet
    private func direct(_ targets: [Item]) async -> [NewsItem] {
        let names = targets.map { ($0.symbol, NewsStore.searchName($0.name)) }
        return await withTaskGroup(of: [NewsItem].self) { g in
            for domain in NewsSources.enabled {
                let source = NewsSources.catalog.flatMap(\.sources).first { $0.domain == domain }?.name ?? domain
                for u in (NewsSources.feeds[domain] ?? []).compactMap(URL.init(string:)) {
                    g.addTask {
                        (await self.rows(u) ?? []).enumerated().map { i, r in
                            NewsItem(title: r.title, source: source, link: r.link, date: r.date,
                                     symbol: names.first { mentions(r.title, $0.1) }?.0, topic: .classify(r.title), rank: i)
                        }
                    }
                }
            }
            return await g.reduce(into: []) { $0 += $1 }
        }
    }

    /// Schlagzeilen, deren Titel alle Wörter nennt (Google trifft sonst auch Artikeltext, Seitenleisten, Kursseiten)
    static func titled(_ list: [NewsItem], _ words: [String]) -> [NewsItem] {
        list.filter { n in words.allSatisfy { n.title.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
    }

    /// Erst gewählte Quellen, dann alle; bevorzugt Treffer mit dem Begriff im Titel.
    /// Nennt kein Titel den Begriff (z. B. トヨタ statt Toyota), bleibt Googles Reihenfolge.
    private func fetchMatching(_ query: String, _ words: [String], symbol: String?, days: Int) async -> [NewsItem]? {
        var sourced: [NewsItem]?
        if !sites.isEmpty {
            sourced = await fetch(query: query + sites, symbol: symbol, days: days)
            if let r = sourced, case let hit = Self.titled(r, words), !hit.isEmpty { return hit }
        }
        let all = await fetch(query: query, symbol: symbol, days: days)
        if let a = all, case let hit = Self.titled(a, words), !hit.isEmpty { return hit }
        if let r = sourced, !r.isEmpty { return r }
        return all
    }

    /// Nachrichten zu einem Wert: exakter Name, erstes Wort muss im Titel stehen.
    /// Google liefert höchstens 100 Treffer nach Relevanz: erst nur den letzten Tag fragen, sonst fehlt das Neueste.
    private func fetchSourced(_ name: String, symbol: String?) async -> [NewsItem]? {
        let first = name.split(whereSeparator: { $0 == " " || $0 == "-" }).first.map(String.init) ?? name
        let today = await fetch(query: "\"\(name)\"" + sites, symbol: symbol, days: 1).map { Self.titled($0, [first]) } ?? []
        if today.count >= 5 { return newest(today, \.date, days: 7, limit: 20) }
        guard let week = await fetchMatching("\"\(name)\"", [first], symbol: symbol, days: 7) else { return today.isEmpty ? nil : today }
        let seen = Set(today.map(\.link))
        return newest(today + week.filter { !seen.contains($0.link) }, \.date, days: 7, limit: 20)
    }

    /// Google-Treffer aus dem Zwischenspeicher oder neu; scheitert der Abruf, bleiben die alten
    private func cached(_ ref: String, _ key: String, maxAge: Double, _ load: () async -> [NewsItem]?) async -> [NewsItem]? {
        let k = ref + "|" + key
        if let (d, list) = cache[k], d.timeIntervalSinceNow > -maxAge { return list }
        if let list = await load() { cache[k] = (Date(), list) }
        return cache[k]?.1
    }

    /// Freie Suche (Suchfeld im Nachrichten-Fenster), in den gewählten Quellen; alle Wörter im Titel
    func search(_ text: String) async -> [NewsItem] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return await fetchMatching(q, q.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"'")) }.filter { !$0.isEmpty }, symbol: nil, days: 30) ?? []
    }

    /// Eigene Werte (Portfolio zuerst, dann Favoriten)
    private func watched(_ store: Store) -> [Item] {
        let real = store.items.filter { !["INDEX", "CURRENCY"].contains(store.quotes[$0.symbol]?.type ?? "") }
        let held = real.filter(\.held)
        let favs = real.filter { $0.favorite && !$0.held }
        return held + favs
    }

    /// Direkte Feeds bei jedem Aufruf, Google je Wert höchstens alle `maxAge` Sekunden
    func refresh(_ store: Store, maxAge: Double = 300) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let key = self.key, targets = watched(store)
        if lastKey != key { items = []; fresh = []; seen = nil }
        let sites = self.sites
        async let feeds = direct(targets)
        async let market = cached("", key, maxAge: maxAge) {
            await self.fetch(query: sites.isEmpty ? nil : String(sites.dropFirst()), symbol: nil, days: 1)
        }
        var all = await feeds + (await market ?? [])
        await withTaskGroup(of: [NewsItem]?.self) { g in
            for (i, it) in targets.prefix(12).enumerated() {   // höchstens 12 Werte bei Google
                if i >= 3, let r = await g.next() { all += r ?? [] }   // höchstens 3 zugleich, sonst drosselt Google
                g.addTask {
                    await self.cached(it.symbol, key, maxAge: maxAge) { await self.fetchSourced(NewsStore.searchName(it.name), symbol: it.symbol) }
                }
            }
            for await r in g { all += r ?? [] }
        }
        guard key == self.key else { loading = false; return await refresh(store, maxAge: maxAge) }   // Sprache/Quellen inzwischen geändert
        failed = all.isEmpty
        guard !all.isEmpty else { return }
        // Doppelte Schlagzeilen (gleicher Link oder Titel) nur einmal, eigener Wert hat Vorrang
        var seen = Set<String>(), out: [NewsItem] = []
        for n in all.sorted(by: { ($0.symbol != nil ? 0 : 1, $1.date) < ($1.symbol != nil ? 0 : 1, $0.date) })
        where seen.insert(n.link).inserted && seen.insert(n.title.lowercased()).inserted {
            out.append(n)
        }
        let old = Set(items.map { $0.title.lowercased() })
        let new = out.filter { !old.contains($0.title.lowercased()) }.map(\.link)
        fresh = old.isEmpty ? [] : Set(new)
        items = newest(out.filter { $0.symbol != nil }, \.date, days: 7, limit: 400)
            + newest(out.filter { $0.symbol == nil }, \.date, days: 2, limit: 80)
        lastKey = key
        let unseen = firstSeen(items.filter { $0.symbol != nil }, \.title, \.date, seen: &self.seen)
        if NewsNotify.on { NewsNotify.post(unseen, store) }
    }

    /// Alle 10 Minuten nach neuen Meldungen sehen, auch bei geschlossenem Fenster
    func watch(_ store: Store) async {
        while true {
            try? await Task.sleep(for: .seconds(20))   // nach dem Start erst die Kurse laden lassen
            if NewsNotify.on, !watched(store).isEmpty, await NewsNotify.allowed() { await refresh(store) }
            try? await Task.sleep(for: .seconds(580))
        }
    }

    /// Google News im Browser öffnen
    func openWeb(_ query: String?) {
        let q = query?.trimmingCharacters(in: .whitespaces)
        guard let u = url(query: q?.isEmpty == false ? q : nil),
              let web = URL(string: u.absoluteString.replacingOccurrences(of: "/rss/", with: "/")) else { return }
        NSWorkspace.shared.open(web)
    }

    /// Nachrichten zu einem einzelnen Wert (Detailansicht)
    func news(for ref: DetailRef, maxAge: Double = 300) async -> [NewsItem] {
        await cached(ref.symbol, key, maxAge: maxAge) { await self.fetchSourced(NewsStore.searchName(ref.name), symbol: ref.symbol) } ?? []
    }
}

/// Mitteilungen zu neuen Meldungen der eigenen Werte
@MainActor enum NewsNotify {
    static let key = "newsNotify"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// Fragt beim ersten Mal nach der Erlaubnis, danach liefert macOS die Antwort
    static func allowed() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Eine Mitteilung je Abruf, egal wie viele Meldungen neu sind
    static func post(_ list: [NewsItem], _ store: Store) {
        guard let first = list.first else { return }
        func name(_ n: NewsItem) -> String { store.items.first { $0.symbol == n.symbol }?.name ?? n.symbol ?? "" }
        let c = UNMutableNotificationContent()
        if list.count == 1 {
            c.title = name(first)
            c.body = first.title
            c.subtitle = first.source
            c.userInfo = ["link": first.link]
        } else {
            c.title = t("New headlines") + " (\(list.count))"
            c.body = list.prefix(3).map { name($0) + ": " + $0.title }.joined(separator: "\n")
            c.userInfo = ["link": ""]
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}

/// Minimaler RSS-Leser für <item><title><link><pubDate><source>
final class RSSParser: NSObject, XMLParserDelegate {
    struct Row { var title = "", link = "", source = "", date = Date.distantPast }
    private var rows: [Row] = []
    private var cur: Row?
    private var text = ""
    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f
    }()

    static func parse(_ data: Data) -> [Row] {
        let p = RSSParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.rows
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if name == "item" { cur = Row() }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard cur != nil else { return }
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title": cur?.title = v
        case "link": cur?.link = v
        case "source": cur?.source = v
        case "pubDate": cur?.date = Self.df.date(from: v) ?? Date.distantPast
        case "item":
            if var r = cur, !r.title.isEmpty, !r.link.isEmpty {
                // Google hängt „ - Quelle“ an den Titel
                if !r.source.isEmpty, r.title.hasSuffix(" - " + r.source) { r.title = String(r.title.dropLast(r.source.count + 3)) }
                rows.append(r)
            }
            cur = nil
        default: break
        }
        text = ""
    }
}

// MARK: Ansicht in der Seitenleiste

/// Welche Nachrichten: eigene Positionen, Favoriten oder Markt allgemein
enum NewsScope: String, CaseIterable { case favorites = "Favorites", portfolio = "Portfolio", all = "All", market = "Market" }

/// Sortierung im Nachrichten-Fenster
enum NewsSort: String, CaseIterable { case newest = "Newest first", relevance = "Most relevant", stock = "By stock", source = "By source" }

struct NewsView: View {
    var large = false
    var onOpen: (String, String) -> Void = { _, _ in }
    var onClose: () -> Void = {}
    @EnvironmentObject var store: Store
    @ObservedObject private var news = NewsStore.shared
    @AppStorage("newsScope") private var scope: NewsScope = .portfolio
    @AppStorage("newsSort") private var sort: NewsSort = .newest
    @State private var expanded: Set<String> = []
    @State private var search = ""
    @State private var found: [NewsItem] = []
    @State private var searching = false

    /// Werte des gewählten Bereichs
    private var values: [Item] {
        switch scope {
        case .portfolio: return store.items.filter(\.held)
        case .favorites: return store.items.filter { $0.favorite && !$0.held }
        case .all: return store.items.filter { $0.held || $0.favorite }
        case .market: return []
        }
    }

    /// Meldungen des Bereichs, bei Suche gefiltert und um Google-Treffer ergänzt
    private var pool: [NewsItem] {
        let syms = Set(values.map(\.symbol))
        let base = news.items.filter { scope == .market ? $0.symbol == nil : $0.symbol.map(syms.contains) ?? false }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return base }
        let local = base.filter { $0.title.lowercased().contains(q) || $0.source.lowercased().contains(q) }
        let seen = Set(local.map(\.link))
        return local + found.filter { !seen.contains($0.link) }
    }

    private var flat: [NewsItem] {
        sort == .relevance ? pool.sorted { ($0.rank, $1.date) < ($1.rank, $0.date) } : pool.sorted { $0.date > $1.date }
    }

    /// Abschnitte je Aktie oder je Quelle, sortiert nach neuester Meldung
    private var groups: [(key: String, list: [NewsItem])] {
        let d = Dictionary(grouping: pool) { sort == .source ? $0.source : ($0.symbol ?? "") }
        return d.map { ($0.key, $0.value.sorted { $0.date > $1.date }) }
            .sorted { ($0.list.first?.date ?? .distantPast) > ($1.list.first?.date ?? .distantPast) }
    }

    /// Nach Aktie gruppieren geht nur bei eigenen Werten
    private var grouped: Bool { sort == .source || (sort == .stock && scope != .market) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(t("News")).font(.system(size: 20, weight: .bold))
                HStack(spacing: 4) {
                    Circle().fill(Color.up).frame(width: 6, height: 6)
                    Text("Live")
                }
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                .help(t("Updates automatically"))
                Spacer()
                Button { Task { await news.refresh(store, maxAge: 30) } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(t("Refresh")).disabled(news.loading)
                Button(action: onClose) { Image(systemName: "xmark") }.help(t("Close"))
            }
            .buttonStyle(HoverButtonStyle()).foregroundStyle(.secondary)
            Picker("", selection: $scope) {
                ForEach(NewsScope.allCases, id: \.self) { Text(t($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().id(store.language)
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(t("Search news"), text: $search).textFieldStyle(.plain)
                    if searching { ProgressView().controlSize(.mini) }
                    else if !search.isEmpty {
                        Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.tertiary)
                    }
                }
                .font(.callout)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(Color(nsColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 7))
                Menu {
                    Picker("", selection: $sort) {
                        ForEach(NewsSort.allCases, id: \.self) { Text(t($0.rawValue)).tag($0) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                } label: {
                    HStack(spacing: 3) {
                        Text(t(sort.rawValue))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .semibold))
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .modifier(HoverBackground())
                .help(t("Sort"))
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if grouped {
                        ForEach(Array(groups.enumerated()), id: \.element.key) { i, g in
                            if i > 0 { Divider().opacity(0.35).padding(.vertical, 8) }
                            section(g.key, g.list)
                        }
                    } else {
                        ForEach(flat.prefix(80)) { n in
                            NewsRow(item: n, fresh: news.fresh.contains(n.link), tag: scope == .market ? nil : n.symbol)
                        }
                    }
                    if pool.isEmpty {
                        HStack {
                            Spacer()
                            if news.loading || searching { ProgressView().controlSize(.small) }
                            else { Text(t(news.failed ? "News couldn't be loaded." : "No news found.")).foregroundStyle(.secondary) }
                            Spacer()
                        }
                        .padding(.top, 40)
                    }
                    Text(t("Headlines directly from the sources and from Google News. Click opens the original source."))
                        .font(.caption).foregroundStyle(.tertiary).padding(.top, 16)
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.never)
        }
        .padding(large ? 28 : 20)
        .frame(maxWidth: large ? 980 : .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task {
            // Live: sofort laden, dann alle 2 Minuten, solange das Seitenfenster offen ist
            while !Task.isCancelled {
                await news.refresh(store)
                try? await Task.sleep(for: .seconds(120))
            }
        }
        .task(id: search) {
            // Nach kurzer Tipp-Pause bei Google News suchen
            found = []
            searching = false
            guard search.trimmingCharacters(in: .whitespaces).count >= 2 else { return }
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled { return }
            searching = true
            let r = await news.search(search)
            if Task.isCancelled { return }   // neuere Eingabe sucht schon, deren Ladeanzeige nicht abschalten
            found = r
            searching = false
        }
    }

    /// Kopf (Aktie → öffnet Detail, oder Quelle), darunter 3 Schlagzeilen, „Mehr“ klappt auf
    private func section(_ key: String, _ list: [NewsItem]) -> some View {
        let open = expanded.contains(key)
        let it = sort == .source ? nil : store.items.first { $0.symbol == key }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if let it {
                    Button { onOpen(it.symbol, it.name) } label: {
                        HStack(spacing: 6) {
                            SymbolTag(symbol: it.symbol)
                            Text(it.name).font(.body.weight(.semibold)).lineLimit(1)
                            if let q = store.quotes[it.symbol] {
                                Text(Fmt.percent(q.changePercent)).font(.subheadline.weight(.medium)).monospacedDigit()
                                    .foregroundStyle(Color.trend(q.changePercent))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(key.isEmpty ? t("Market") : key).font(.body.weight(.semibold)).lineLimit(1)
                }
                Spacer()
                if list.count > 3 {
                    Button(t(open ? "Less" : "More")) {
                        if open { expanded.remove(key) } else { expanded.insert(key) }
                    }
                    .buttonStyle(HoverButtonStyle()).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8).padding(.bottom, 2)
            ForEach(list.prefix(open ? 12 : 3)) {
                NewsRow(item: $0, fresh: news.fresh.contains($0.link), tag: sort == .source && scope != .market ? $0.symbol : nil)
            }
        }
    }
}

/// Kleines Kürzel-Schild (Nachrichten)
struct SymbolTag: View {
    let symbol: String
    var body: some View {
        Text(symbol).font(.caption.weight(.bold)).monospaced()
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Color(nsColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 4))
    }
}

struct NewsRow: View {
    let item: NewsItem
    var fresh = false        // seit dem letzten Live-Abruf neu
    var tag: String? = nil   // Kürzel des Werts, wenn die Liste nicht nach Aktie gruppiert ist
    @State private var hover = false

    var body: some View {
        Button {
            // nur Web-Links aus fremden Feeds öffnen, nie file:// oder App-Schemata
            if let u = URL(string: item.link), ["http", "https"].contains(u.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(u) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if fresh { Circle().fill(Color.accentColor).frame(width: 7, height: 7) }
                    Text(item.title).font(.body).lineLimit(3).multilineTextAlignment(.leading)
                        .foregroundStyle(.primary)
                }
                HStack(spacing: 5) {
                    if let tag { SymbolTag(symbol: tag) }
                    Text(item.source)
                    Text("·")
                    Text(item.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated).locale(L.locale))
                }
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.vertical, 6).padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(hover ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Abschnitt in der Detailansicht: neueste Nachrichten zu genau diesem Wert
struct NewsSection: View {
    let ref: DetailRef
    @State private var list: [NewsItem]?
    @State private var more = false
    @State private var loading = false

    var body: some View {
        Section2(title: t("News"), trailing: AnyView(HStack(spacing: 2) {
            if (list?.count ?? 0) > 4 {
                Button(t(more ? "Less" : "More")) { more.toggle() }.font(.callout)
            }
            Button {
                Task { loading = true; list = await NewsStore.shared.news(for: ref, maxAge: 30); loading = false }
            } label: { Image(systemName: "arrow.clockwise").font(.subheadline) }
            .help(t("Refresh")).disabled(loading)
        }.buttonStyle(HoverButtonStyle()).foregroundStyle(.secondary))) {
            if let list {
                if list.isEmpty {
                    Text(t("No news found.")).font(.callout).foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(list.prefix(more ? 12 : 4)) { NewsRow(item: $0) }
                    }
                    .padding(.horizontal, -8)
                }
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: ref.symbol) { list = await NewsStore.shared.news(for: ref) }
    }
}
