import Foundation
import UserNotifications

/// Import von Positionen aus CSV (eigene Vorlage oder ähnliche Exporte) und Tickerbird-Sicherungen.
///
/// CSV: erste Zeile = Spaltennamen, Trennzeichen ; , oder Tab. Erkannte Spalten (Groß-/Kleinschreibung egal):
///  - Symbol | Ticker            – Yahoo-Symbol, z. B. AAPL, EUNL.DE
///  - ISIN | WKN                 – wird über die Suche in ein Symbol übersetzt
///  - Name                       – nur Anzeige / letzte Suchhilfe
///  - Shares | Quantity | Stück | Anzahl | Menge
///  - Buy price | Kaufkurs | Einstandskurs | Avg price   (je Stück, Handelswährung)
///  - Invested | Investiert | Einstandswert | Cost       (gesamt; wird durch Stückzahl geteilt)
///  - Value | Wert | Marktwert   (nur wenn keine Stückzahl: Stückzahl = Wert / aktueller Kurs)
///  - Portfolio | Depot          (fehlt → aktuelles Depot; neues Depot wird angelegt)
extension Store {
    static let importColumns: [String: [String]] = [
        "symbol": ["symbol", "ticker"],
        "isin": ["isin", "wkn"],
        "name": ["name", "bezeichnung", "titel", "wertpapier"],
        "shares": ["shares", "quantity", "qty", "stück", "stueck", "anzahl", "menge", "units"],
        "buy": ["buy price", "buyprice", "kaufkurs", "einstandskurs", "avg price", "average price", "purchase price", "ø kaufkurs"],
        "invested": ["invested", "investiert", "einstandswert", "cost", "cost basis", "kaufwert"],
        "value": ["value", "wert", "marktwert", "market value"],
        "portfolio": ["portfolio", "depot", "account", "konto"],
    ]

    func importFiles(_ urls: [URL]) {
        Task {
            var messages: [String] = []
            for url in urls {
                guard let data = try? Data(contentsOf: url) else { messages.append(t("Could not read this file.")); continue }
                if url.pathExtension.lowercased() == "json" {
                    messages.append(importData(data) ? t("Imported.") : t("This file is not a Tickerbird backup."))
                } else {
                    messages.append(await importCSV(data, url: url))
                }
            }
            let text = messages.joined(separator: "\n")
            importMessage = text
            let content = UNMutableNotificationContent()
            content.title = "Tickerbird"
            content.body = text
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { ok, _ in
                if ok { UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)) }
            }
        }
    }

    private func importCSV(_ data: Data, url: URL) async -> String {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return t("Could not read this file.")
        }
        let lines = text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let header = lines.first else { return t("Could not read this file.") }
        let sep: Character = header.contains(";") ? ";" : header.contains("\t") ? "\t" : ","
        func split(_ l: String) -> [String] {
            var out: [String] = [], cur = "", quoted = false
            for ch in l {
                if ch == "\"" { quoted.toggle() } else if ch == sep && !quoted { out.append(cur); cur = "" } else { cur.append(ch) }
            }
            out.append(cur)
            return out.map { $0.trimmingCharacters(in: .whitespaces) }
        }
        let cols = split(header).map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}\" ")) }
        let rows = lines.dropFirst().map(split)
        if let c = transactionColumns(cols, rows: rows) {
            let tr = ["transaction_id", "asset_class", "counterparty_iban"].allSatisfy(cols.contains)
            let depot = tr ? "Trade Republic" : url.deletingPathExtension().lastPathComponent
            return await importTransactions(rows, c, depot: depot, tradeRepublic: tr)
        }
        var idx: [String: Int] = [:]
        for (key, names) in Self.importColumns {
            if let i = cols.firstIndex(where: { names.contains($0) }) { idx[key] = i }
        }
        guard idx["symbol"] != nil || idx["isin"] != nil || idx["name"] != nil,
              idx["shares"] != nil || idx["value"] != nil else {
            return t("Could not read this file.")
        }

        var imported = 0
        var missing: [String] = []
        for line in lines.dropFirst() {
            let f = split(line)
            func v(_ k: String) -> String? {
                guard let i = idx[k], i < f.count, !f[i].isEmpty else { return nil }
                return f[i].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
            let label = v("symbol") ?? v("isin") ?? v("name") ?? "?"
            guard let (symbol, name) = await resolve(symbol: v("symbol"), isin: v("isin"), name: v("name")),
                  let q = try? await Market.quote(symbol) else {
                if let s = v("shares").flatMap(parseNumber), s > 0, let key = v("isin") ?? v("symbol") ?? v("name") {
                    var buy = v("buy").flatMap(parseNumber)
                    if buy == nil, let inv = v("invested").flatMap(parseNumber) { buy = inv / s }
                    let cur = v("currency").flatMap { $0.count == 3 ? $0.uppercased() : nil } ?? displayCurrency
                    addUnpriced(key: key, name: v("name") ?? label, currency: cur, shares: s, buy: buy,
                                pid: portfolioID(named: v("portfolio")))
                    imported += 1
                }
                missing.append(label); continue
            }
            quotes[symbol] = q

            var shares = v("shares").flatMap(parseNumber)
            if shares == nil, let value = v("value").flatMap(parseNumber),
               let inQuote = await convert(value, from: displayCurrency, to: q.currency), q.price > 0 {
                shares = inQuote / q.price
            }
            guard let s = shares, s > 0 else { missing.append(label); continue }
            var buy = v("buy").flatMap(parseNumber)
            if buy == nil, let inv = v("invested").flatMap(parseNumber) { buy = inv / s }

            let pid = portfolioID(named: v("portfolio"))
            var it = items.first { $0.symbol == symbol } ?? Item(symbol: symbol, name: name ?? q.name ?? symbol, favorite: false)
            it.positions[pid] = Position(shares: s, buyPrice: buy)
            update(it)
            imported += 1
        }
        Task { await refresh() }
        var msg = t("Imported positions:") + " \(imported)"
        msg += missingNote(missing)
        return msg
    }

    /// Spalten einer Buchungsliste (eine Zeile je Kauf/Verkauf/Dividende …)
    struct TxColumns {
        var type: Int, id: Int, shares: Int
        var price: Int?, amount: Int?, name: Int?, date: Int?, currency: Int?, assetClass: Int?, description: Int?, fee: Int?
    }

    static let buyWords = ["BUY", "KAUF", "SPARPLAN", "SAVINGS", "PURCHASE", "ACHAT", "COMPRA", "ACQUISTO", "ZUGANG", "EINBUCHUNG"]
    static let sellWords = ["SELL", "VERKAUF", "SALE", "VENTE", "VENTA", "VENDITA", "ABGANG", "AUSBUCHUNG"]

    /// Allgemeine Buchungsliste erkennen: Spalte mit Kauf/Verkauf, Kennung (ISIN/Symbol) und Stückzahl
    private func transactionColumns(_ cols: [String], rows: [[String]]) -> TxColumns? {
        func find(_ names: [String]) -> Int? { cols.firstIndex { names.contains($0) } }
        guard let type = find(["type", "typ", "transaktionsart", "buchungsart", "art", "transaction type", "transaktion", "action", "aktion", "geschäftsart", "orderart"]),
              let id = find(["isin", "wkn", "symbol", "ticker"]),
              let shares = find(Self.importColumns["shares"]! + ["nominal", "stücke"]) else { return nil }
        let isTx = rows.contains { f in
            guard type < f.count else { return false }
            let v = f[type].uppercased()
            return (Self.buyWords + Self.sellWords).contains { v.contains($0) }
        }
        guard isTx else { return nil }
        return TxColumns(type: type, id: id, shares: shares,
                         price: find(["price", "kurs", "preis", "ausführungskurs"] + Self.importColumns["buy"]!),
                         amount: find(["amount", "betrag", "total", "gesamt", "gesamtbetrag", "kurswert"]),
                         name: find(Self.importColumns["name"]!),
                         date: find(["datetime", "date", "datum", "buchungstag", "handelstag", "valuta", "ausführungsdatum"]),
                         currency: find(["currency", "währung", "waehrung"]),
                         assetClass: find(["asset_class", "assetklasse", "gattung"]),
                         description: find(["description", "beschreibung", "buchungstext"]),
                         fee: find(["fee", "fees", "gebühr", "gebühren", "provision", "entgelt"]))
    }

    /// Buchungsliste zusammenrechnen: Bestand = Käufe − Verkäufe, Kaufkurs = Durchschnittskosten.
    /// Ergebnis ersetzt das Depot `depot`. Beispiel: Trade-Republic-„Transaktionsexport“.
    private func importTransactions(_ rows: [[String]], _ c: TxColumns, depot: String, tradeRepublic: Bool) async -> String {
        struct Hold { var name: String; var crypto: Bool; var shares = 0.0; var cost = 0.0; var currency: String; var longNames: [String] = []; var lastPrice = 0.0 }
        func num(_ s: String) -> Double? { tradeRepublic ? Double(s) : parseNumber(s) }
        /// Datum sortierbar machen (TT.MM.JJJJ → JJJJ-MM-TT)
        func sortKey(_ s: String) -> String {
            let p = s.split(separator: " ").first.map(String.init) ?? s
            let d = p.split(separator: ".")
            if d.count == 3, d[2].count == 4 { return "\(d[2])-\(d[1].count == 1 ? "0" : "")\(d[1])-\(d[0].count == 1 ? "0" : "")\(d[0])" + s.dropFirst(p.count) }
            return s
        }
        let fallbackCurrency = tradeRepublic ? "EUR" : displayCurrency
        var hold: [String: Hold] = [:]
        var order: [String] = []
        let sorted = c.date.map { i in rows.sorted { a, b in i < a.count && i < b.count && sortKey(a[i]) < sortKey(b[i]) } } ?? rows
        for f in sorted {
            func v(_ i: Int?) -> String { guard let i, i < f.count else { return "" }; return f[i] }
            let sym = v(c.id), type = v(c.type).uppercased()
            // Nur Käufe/Verkäufe ändern den Bestand (Dividendenzeilen enthalten oft auch eine Stückzahl!)
            let isSell = Self.sellWords.contains { type.contains($0) }
            let isBuy = !isSell && Self.buyWords.contains { type.contains($0) }
            guard isBuy || isSell, !sym.isEmpty, let qty = num(v(c.shares)), qty != 0 else { continue }
            var price = num(v(c.price)) ?? 0
            if price <= 0, let amt = num(v(c.amount)) { price = abs(amt) / abs(qty) }
            if hold[sym] == nil {
                hold[sym] = Hold(name: v(c.name).trimmingCharacters(in: .whitespaces),
                                 crypto: v(c.assetClass).uppercased() == "CRYPTO", currency: fallbackCurrency)
                order.append(sym)
            }
            var h = hold[sym]!
            if v(c.currency).count == 3 { h.currency = v(c.currency) }
            // Voller Name aus der Beschreibung, z. B. „Buy trade IE00B4ND3602 iShares Physical Gold ETC, quantity: …“
            if let r = v(c.description).range(of: sym),
               let n = v(c.description)[r.upperBound...].components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces),
               n.count > 3, !h.longNames.contains(n) {
                h.longNames.append(n)
            }
            let q = abs(qty)
            if price > 0 { h.lastPrice = price }
            if isSell {
                if h.shares > 0 { h.cost *= max(0, h.shares - q) / h.shares }
                h.shares -= q
            } else {
                h.shares += q
                h.cost += q * price + abs(num(v(c.fee)) ?? 0)   // Kaufgebühr zählt zum Einstand (wie bei TR)
            }
            if h.shares < 1e-9 { h.shares = 0; h.cost = 0 }
            hold[sym] = h
        }

        let pid = portfolioID(named: depot)
        // Alte Positionen dieses Depots entfernen (verkaufte Werte verschwinden so auch)
        items = items.compactMap { var it = $0; it.positions[pid] = nil; return (!it.favorite && !it.held) ? nil : it }

        var imported = 0
        var missing: [String] = []
        for key in order {
            guard let h = hold[key], h.shares > 0 else { continue }
            let label = h.name.isEmpty ? key : h.name
            let found: (String, String?)?
            if h.crypto, (try? await Market.quote("\(key)-\(h.currency)")) != nil {
                found = ("\(key)-\(h.currency)", h.name)
            } else if (try? await Market.quote(key)) != nil {
                found = (key, h.name.isEmpty ? nil : h.name)
            } else {
                found = await resolveEuro(isin: key, name: h.name, longNames: h.longNames,
                                          refPrice: h.lastPrice, refCurrency: h.currency)
            }
            guard var (symbol, name) = found, var q = try? await Market.quote(symbol) else {
                addUnpriced(key: key, name: label, currency: h.currency, shares: h.shares,
                            buy: h.cost > 0 ? h.cost / h.shares : nil, pid: pid)
                imported += 1
                missing.append(label); continue
            }
            // TR rechnet mit Lang & Schwarz bis 23 Uhr; Xetra schließt 17:35. Stuttgart handelt bis 22 Uhr → näher an TR.
            if tradeRepublic, symbol.hasSuffix(".DE") {
                for suf in [".SG", ".DU"] {
                    if let late = try? await Market.quote(String(symbol.dropLast(3)) + suf),
                       late.price > 0, late.currency == q.currency, abs(late.price / q.price - 1) < 0.05 {
                        symbol = String(symbol.dropLast(3)) + suf; q = late; break
                    }
                }
            }
            quotes[symbol] = q
            var buy: Double? = h.cost > 0 ? h.cost / h.shares : nil
            if let b = buy { buy = await convert(b, from: h.currency, to: q.currency) }
            var it = items.first { $0.symbol == symbol } ?? Item(symbol: symbol, name: name ?? q.name ?? symbol, favorite: false)
            it.positions[pid] = Position(shares: h.shares, buyPrice: buy)
            update(it)
            imported += 1
        }
        activePortfolio = pid
        if tradeRepublic { displayCurrency = "EUR" }   // Werte wie in der TR-App
        Task { await refresh() }
        var msg = depot + " – " + t("Imported positions:") + " \(imported)"
        msg += missingNote(missing)
        return msg
    }

    /// ISIN → Symbol am bevorzugten Börsenplatz (Einstellungen, Standard USA).
    /// Reihenfolge: Treffer der ISIN-Suche → Kürzel + Börsenendung → Namenssuche → anderer regulärer Börsenplatz → OTC
    private func resolveEuro(isin: String, name: String, longNames: [String] = [],
                             refPrice: Double = 0, refCurrency: String = "EUR") async -> (String, String?)? {
        let display: String? = name.isEmpty ? nil : name
        /// Passt der Kurs grob zum letzten Kauf-/Verkaufskurs? (schließt ähnliche, aber andere Produkte aus)
        func plausible(_ symbol: String) async -> Bool {
            guard refPrice > 0 else { return true }
            guard let q = try? await Market.quote(symbol), q.price > 0,
                  let p = await convert(q.currency == "GBp" ? q.price / 100 : q.price,
                                        from: q.currency == "GBp" ? "GBP" : q.currency, to: refCurrency) else { return false }
            let ratio = p / refPrice
            return ratio > 0.5 && ratio < 2
        }
        let kinds = ["EQUITY", "ETF", "MUTUALFUND"]
        let results = ((try? await Market.search(isin)) ?? []).filter { kinds.contains($0.type) }
        if let x = results.first(where: inMarket) { return (x.symbol, display ?? x.name) }
        let suffixes = Self.markets.first { $0.code == market }?.suffixes ?? [""]
        if suffixes != [""] {
            for r in results {
                let base = r.symbol.components(separatedBy: ".").first ?? r.symbol
                for suf in suffixes where (try? await Market.quote(base + suf)) != nil { return (base + suf, display ?? r.name) }
            }
        }
        // Namenssuche: Treffer am bevorzugten Platz nur, wenn der Kurs passt (sonst ähnliches, aber anderes Produkt)
        var byName: [SearchResult] = []
        for q in longNames + [name] where !q.isEmpty {
            let found = ((try? await Market.search(q)) ?? []).filter { kinds.contains($0.type) }
            for x in found where inMarket(x) {
                if await plausible(x.symbol) { return (x.symbol, display ?? x.name) }
            }
            byName += found.filter { $0.name.caseInsensitiveCompare(q) == .orderedSame }
        }
        // Sonst: regulärer Börsenplatz vor OTC (OTC-Kurse sind oft veraltet), Euro-Börsen für Nicht-US-Nutzer zuerst
        let euro = [".DE", ".F", ".SG", ".MU", ".DU", ".AS", ".PA", ".MI", ".VI", ".MC", ".BR"]
        func rank(_ r: SearchResult) -> Int {
            if r.exchange.contains("OTC") { return 99 }
            let e = euro.firstIndex { r.symbol.hasSuffix($0) } ?? 50
            return market == "US" ? (r.symbol.contains(".") ? 1 : 0) : e
        }
        let fallback = (results + byName).min { rank($0) < rank($1) }
        if let x = fallback { return (x.symbol, display ?? x.name) }
        return await resolve(symbol: nil, isin: isin, name: name)
    }

    /// Depot nach Name finden oder anlegen; ohne Angabe das aktive (bei „Alle“ das erste)
    private func portfolioID(named name: String?) -> String {
        if let name, !name.isEmpty {
            if let p = portfolios.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return p.id }
            let p = Portfolio(id: UUID().uuidString, name: name)
            portfolios.append(p)
            return p.id
        }
        return activePortfolio != Self.allPortfolios ? activePortfolio : (portfolios.first?.id ?? Self.mainPortfolio)
    }

    /// Symbol direkt prüfen, sonst über ISIN/WKN/Name suchen (Aktien und ETFs bevorzugt)
    /// Nicht gefundenen Wert trotzdem ins Depot legen: Kurs trägt der Nutzer dann per „Kurs eintragen“ ein
    private func addUnpriced(key: String, name: String, currency: String, shares: Double, buy: Double?, pid: String) {
        let symbol = key.uppercased()
        if SymbolInfo.get(symbol) == nil {
            SymbolInfo.remember(symbol, .init(currency: currency, name: name, type: "EQUITY", exchange: ""))
        }
        var it = items.first { $0.symbol == symbol } ?? Item(symbol: symbol, name: name, favorite: false)
        it.positions[pid] = Position(shares: shares, buyPrice: buy)
        update(it)
    }

    private func missingNote(_ missing: [String]) -> String {
        missing.isEmpty ? "" : "\n" + t("Added without price – enter it manually:") + " " + missing.prefix(8).joined(separator: ", ")
    }

    private func resolve(symbol: String?, isin: String?, name: String?) async -> (String, String?)? {
        if let symbol, (try? await Market.quote(symbol)) != nil { return (symbol, name) }
        for query in [isin, symbol, name].compactMap({ $0 }) {
            guard let results = try? await Market.search(query), !results.isEmpty else { continue }
            let best = results.first { ["EQUITY", "ETF", "MUTUALFUND"].contains($0.type) } ?? results[0]
            return (best.symbol, name ?? best.name)
        }
        return nil
    }
}
