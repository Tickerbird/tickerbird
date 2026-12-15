import Foundation

/// Kurse, Suche, Charts von Yahoo Finance: inoffizielle Schnittstelle ohne Konto/Schlüssel, nur für die persönliche Nutzung.
enum Yahoo {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"]
        c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()

    private static func json(_ url: String) async throws -> [String: Any] {
        guard let u = URL(string: url) else { throw MarketError.unsupported }
        let (d, r) = try await session.data(from: u)
        let code = (r as? HTTPURLResponse)?.statusCode ?? 0
        if code == 429 { throw MarketError.sourceBusy }
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw MarketError.unsupported }
        return o
    }

    private static func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-._~"))) ?? s
    }

    /// v8 chart: (meta, Punkte)
    static func chart(_ s: String, range: String, interval: String) async throws -> ([String: Any], [PricePoint]) {
        let host = Bool.random() ? "query1" : "query2"
        let o = try await json("https://\(host).finance.yahoo.com/v8/finance/chart/\(enc(s))?range=\(range)&interval=\(interval)&includePrePost=false")
        guard let res = (o["chart"] as? [String: Any])?["result"] as? [[String: Any]], let r = res.first,
              let meta = r["meta"] as? [String: Any] else { throw MarketError.unsupported }
        let ts = r["timestamp"] as? [Double] ?? []
        let q = ((r["indicators"] as? [String: Any])?["quote"] as? [[String: Any]])?.first
        let closes = q?["close"] as? [Any] ?? []
        var pts: [PricePoint] = []
        for (i, t) in ts.enumerated() where i < closes.count {
            if let c = closes[i] as? Double { pts.append(PricePoint(id: pts.count, date: Date(timeIntervalSince1970: t), close: c)) }
        }
        remember(s, meta)
        return (meta, pts)
    }

    /// Yahoo-Typ → interner Typ („CRYPTOCURRENCY“ enthält „currency“, daher zuerst prüfen)
    private static func kind(_ t: String) -> String? {
        t.lowercased().contains("crypto") ? "CRYPTOCURRENCY" : Sym.yahooType(t)
    }

    private static func remember(_ s: String, _ m: [String: Any]) {
        let old = SymbolInfo.get(s)
        let name = (m["longName"] as? String) ?? (m["shortName"] as? String) ?? old?.name ?? s
        let type = kind(m["instrumentType"] as? String ?? "") ?? old?.type ?? Sym.guessType(s)
        let e = SymbolInfo.Entry(currency: m["currency"] as? String ?? old?.currency ?? "", name: name, type: type,
                                 exchange: m["fullExchangeName"] as? String ?? old?.exchange ?? "")
        if old?.currency != e.currency || old?.name != e.name || old?.exchange != e.exchange { SymbolInfo.remember(s, e) }
    }

    static func quote(_ s: String) async throws -> Quote {
        let (m, pts) = try await chart(s, range: "1d", interval: "5m")
        guard let price = m["regularMarketPrice"] as? Double else { throw MarketError.unsupported }
        let prev = (m["previousClose"] as? Double) ?? (m["chartPreviousClose"] as? Double) ?? price
        let time = (m["regularMarketTime"] as? Double).map(Date.init(timeIntervalSince1970:))
        return Quote(price: price, previousClose: prev, currency: m["currency"] as? String ?? SymbolInfo.currency(s),
                     name: (m["longName"] as? String) ?? (m["shortName"] as? String),
                     closes: [prev] + pts.map(\.close), state: Sym.state(s, quoteTime: time),
                     type: SymbolInfo.type(s), time: time)
    }

    static func search(_ text: String) async throws -> [SearchResult] {
        let o = try await json("https://query2.finance.yahoo.com/v1/finance/search?q=\(enc(text))&quotesCount=15&newsCount=0&listsCount=0")
        let quotes = o["quotes"] as? [[String: Any]] ?? []
        return quotes.compactMap { r in
            guard let s = r["symbol"] as? String, let type = kind(r["quoteType"] as? String ?? "") else { return nil }
            let name = (r["longname"] as? String) ?? (r["shortname"] as? String) ?? s
            return SearchResult(symbol: s, name: name, type: type, exchange: r["exchDisp"] as? String ?? "")
        }
    }

    static func history(_ s: String, range: String, interval: String) async throws -> History {
        let (m, pts) = try await chart(s, range: range, interval: interval)
        var meta = m
        if meta["instrumentType"] == nil { meta["instrumentType"] = SymbolInfo.type(s) }
        let prev = range == "1d" ? ((m["previousClose"] as? Double) ?? (m["chartPreviousClose"] as? Double)) : nil
        return History(points: pts, previousClose: prev, meta: meta)
    }

    /// Kennzahlen aus den Chart-Metadaten (quoteSummary bräuchte Cookie/Crumb)
    static func summary(_ s: String) async throws -> [String: Any] {
        let (m, _) = try await chart(s, range: "1d", interval: "1d")
        func v(_ k: String) -> [String: Double]? { (m[k] as? Double).map { ["raw": $0] } }
        var sd: [String: Any] = [:]
        for (out, k) in [("dayHigh", "regularMarketDayHigh"), ("dayLow", "regularMarketDayLow"), ("volume", "regularMarketVolume"),
                         ("previousClose", "chartPreviousClose"), ("fiftyTwoWeekHigh", "fiftyTwoWeekHigh"), ("fiftyTwoWeekLow", "fiftyTwoWeekLow")] {
            if let x = v(k) { sd[out] = x }
        }
        var out: [String: Any] = ["summaryDetail": sd]
        if let n = (m["longName"] as? String) ?? (m["shortName"] as? String) { out["price"] = ["longName": n] }
        return out
    }
}
