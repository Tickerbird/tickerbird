import Foundation

enum MarketError: Error, Equatable {
    case sourceBusy, unsupported

    /// Englischer Schlüssel für t()
    var message: String {
        switch self {
        case .sourceBusy: return "The free price source is busy. Please try again in a minute."
        case .unsupported: return "Not available from this data source."
        }
    }
}

/// Thread-sicherer kleiner Speicher
final class Locked<T>: @unchecked Sendable {
    private var value: T
    private let lock = NSLock()
    init(_ v: T) { value = v }
    func get() -> T { lock.lock(); defer { lock.unlock() }; return value }
    func mutate<R>(_ f: (inout T) -> R) -> R { lock.lock(); defer { lock.unlock() }; return f(&value) }
}

// MARK: - Netz

enum Net {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpAdditionalHeaders = ["User-Agent": "Tickerbird/1.0 (macOS)"]
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 12
        return URLSession(configuration: c)
    }()

    static func text(_ url: URL) async throws -> String {
        let (data, _) = try await session.data(from: url)
        return String(decoding: data, as: UTF8.self)
    }
}

extension Dictionary where Key == String, Value == Any {
    /// Zahl aus JSON (auch als Text, "NA" → nil)
    func d(_ k: String) -> Double? {
        if let v = self[k] as? Double { return v }
        if let v = self[k] as? Int { return Double(v) }
        if let s = self[k] as? String { return Double(s) }
        return nil
    }
}

// MARK: - Symbole (intern im bisherigen Format, z. B. SAP.DE, ^GDAXI, EURUSD=X, BTC-USD)

enum Sym {
    static let commodities = ["GC=F": "XAUUSD", "SI=F": "XAGUSD", "PL=F": "XPTUSD", "PA=F": "XPDUSD"]

    static func isFX(_ s: String) -> Bool { s.hasSuffix("=X") }
    static func isCrypto(_ s: String) -> Bool { s.contains("-") && ["-USD", "-EUR", "-GBP", "-CHF", "-USDT"].contains { s.hasSuffix($0) } }
    static func isIndex(_ s: String) -> Bool { s.hasPrefix("^") || s == "000001.SS" }

    static func suffix(_ s: String) -> String {
        guard let dot = s.lastIndex(of: "."), !isIndex(s) else { return "" }
        return String(s[dot...])
    }

    /// FX-Paar (Basis, Gegenwährung); "EUR=X" heißt USD→EUR
    static func pair(_ s: String) -> (String, String)? {
        guard isFX(s) else { return nil }
        let c = String(s.dropLast(2)).uppercased()
        if c.count == 6 { return (String(c.prefix(3)), String(c.suffix(3))) }
        if c.count == 3 { return ("USD", c) }
        return nil
    }

    static func yahooType(_ t: String) -> String? {
        let l = t.lowercased()
        if l.contains("etf") || l == "etp" { return "ETF" }
        if l.contains("fund") { return "MUTUALFUND" }
        if l.contains("index") { return "INDEX" }
        if l.contains("currency") || l == "forex" { return "CURRENCY" }
        if l.contains("crypto") { return "CRYPTOCURRENCY" }
        if l.contains("stock") || l == "equity" || l == "adr" || l == "reit" { return "EQUITY" }
        return nil
    }

    static func guessType(_ s: String) -> String {
        if isIndex(s) { return "INDEX" }
        if isFX(s) { return "CURRENCY" }
        if s.hasSuffix("=F") { return "FUTURE" }
        if isCrypto(s) { return "CRYPTOCURRENCY" }
        return "EQUITY"
    }

    static func guessCurrency(_ s: String) -> String {
        if let p = pair(s) { return p.1 }
        if let c = commodities[s] { return String(c.suffix(3)) }
        if isCrypto(s), let dash = s.lastIndex(of: "-") { return String(s[s.index(after: dash)...]) }
        if isIndex(s) {
            switch s {
            case "^GDAXI", "^MDAXI", "^TECDAX", "^SDAXI", "^STOXX50E", "^FCHI", "^ATX", "^AEX", "^IBEX", "^FTSEMIB": return "EUR"
            case "^FTSE": return "GBP"
            case "^SSMI": return "CHF"
            case "^N225": return "JPY"
            case "^HSI": return "HKD"
            case "000001.SS": return "CNY"
            default: return "USD"
            }
        }
        switch suffix(s) {
        case "": return "USD"
        case ".L": return "GBp"
        case ".SW": return "CHF"
        case ".ST": return "SEK"
        case ".CO": return "DKK"
        case ".OL": return "NOK"
        case ".T": return "JPY"
        case ".HK": return "HKD"
        case ".SS", ".SZ": return "CNY"
        case ".TO", ".V": return "CAD"
        case ".AX": return "AUD"
        case ".KS": return "KRW"
        case ".NS": return "INR"
        case ".SA": return "BRL"
        case ".MX": return "MXN"
        case ".JO": return "ZAc"
        case ".WA": return "PLN"
        case ".IS": return "TRY"
        default: return "EUR"
        }
    }

    /// Zeitzone des Handelsplatzes (Google liefert tradetime in Ortszeit der Börse)
    static func timeZone(_ s: String) -> TimeZone { TimeZone(identifier: venue(s).tz) ?? .current }

    // Handelszeiten (ohne Feiertage; veraltete Kurse gelten als geschlossen)
    private static func venue(_ s: String) -> (tz: String, open: Int, close: Int) {
        let berlin = ("Europe/Berlin", 9 * 60, 17 * 60 + 30), paris = ("Europe/Paris", 9 * 60, 17 * 60 + 30)
        switch s {
        case "^GDAXI", "^MDAXI", "^TECDAX", "^SDAXI": return berlin
        case "^STOXX50E", "^FCHI", "^AEX", "^IBEX", "^FTSEMIB": return paris
        case "^FTSE": return ("Europe/London", 8 * 60, 16 * 60 + 30)
        case "^SSMI": return ("Europe/Zurich", 9 * 60, 17 * 60 + 30)
        case "^ATX": return ("Europe/Vienna", 9 * 60, 17 * 60 + 30)
        case "^N225": return ("Asia/Tokyo", 9 * 60, 15 * 60 + 30)
        case "^HSI": return ("Asia/Hong_Kong", 9 * 60 + 30, 16 * 60)
        case "000001.SS": return ("Asia/Shanghai", 9 * 60 + 30, 15 * 60)
        default: break
        }
        switch suffix(s) {
        case ".DE": return berlin
        case ".F", ".SG", ".MU", ".DU", ".HM", ".BE": return ("Europe/Berlin", 8 * 60, 22 * 60)
        case ".L", ".IR": return ("Europe/London", 8 * 60, 16 * 60 + 30)
        case ".PA", ".AS", ".BR", ".MI", ".MC", ".LS", ".VI", ".WA": return paris
        case ".SW": return ("Europe/Zurich", 9 * 60, 17 * 60 + 30)
        case ".ST", ".CO", ".HE", ".OL": return ("Europe/Stockholm", 9 * 60, 17 * 60 + 30)
        case ".T": return ("Asia/Tokyo", 9 * 60, 15 * 60 + 30)
        case ".HK": return ("Asia/Hong_Kong", 9 * 60 + 30, 16 * 60)
        case ".SS", ".SZ": return ("Asia/Shanghai", 9 * 60 + 30, 15 * 60)
        case ".TO", ".V": return ("America/Toronto", 9 * 60 + 30, 16 * 60)
        case ".AX": return ("Australia/Sydney", 10 * 60, 16 * 60)
        case ".KS": return ("Asia/Seoul", 9 * 60, 15 * 60 + 30)
        case ".NS": return ("Asia/Kolkata", 9 * 60 + 15, 15 * 60 + 30)
        default: return ("America/New_York", 9 * 60 + 30, 16 * 60)
        }
    }

    static func state(_ s: String, quoteTime: Date?) -> MarketState {
        if isCrypto(s) { return .open }
        let now = Date()
        if isFX(s) || commodities[s] != nil {
            var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
            let wd = cal.component(.weekday, from: now), h = cal.component(.hour, from: now)
            if wd == 7 || (wd == 1 && h < 22) || (wd == 6 && h >= 22) { return .closed }
            return .open
        }
        let v = venue(s)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: v.tz) ?? .current
        let c = cal.dateComponents([.weekday, .hour, .minute], from: now)
        guard let wd = c.weekday, wd != 1, wd != 7 else { return .closed }
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        guard m >= v.open, m < v.close else { return .closed }
        // Feiertag: Kurs seit Stunden unverändert alt
        if let qt = quoteTime, now.timeIntervalSince(qt) > 3 * 3600 { return .closed }
        return .open
    }
}

/// Zusatzwissen je Symbol aus Suchtreffern (Währung, Name, Art), dauerhaft gespeichert
enum SymbolInfo {
    struct Entry: Codable { var currency: String; var name: String; var type: String; var exchange: String }
    private static let key = "symbolInfo"
    private static let store = Locked<[String: Entry]>({
        guard let d = UserDefaults.standard.data(forKey: "symbolInfo"),
              let v = try? JSONDecoder().decode([String: Entry].self, from: d) else { return [:] }
        return v
    }())

    static func get(_ s: String) -> Entry? { store.get()[s] }

    static func remember(_ s: String, _ e: Entry) {
        let snapshot: [String: Entry] = store.mutate { $0[s] = e; return $0 }
        if let d = try? JSONEncoder().encode(snapshot) { UserDefaults.standard.set(d, forKey: key) }
    }

    static func currency(_ s: String) -> String {
        if let c = get(s)?.currency, !c.isEmpty { return c }
        return Sym.guessCurrency(s)
    }

    static func type(_ s: String) -> String { get(s)?.type ?? Sym.guessType(s) }
}

// MARK: - EZB-Referenzkurse (frei, Quelle: Europäische Zentralbank)

enum ECB {
    /// Tag → (Währung → Einheiten pro 1 EUR)
    private static let cache = Locked<(date: Date, days: [(Date, [String: Double])])?>(nil)

    static func days() async throws -> [(Date, [String: Double])] {
        if let c = cache.get(), Date().timeIntervalSince(c.date) < 3600 { return c.days }
        let xml = try await Net.text(URL(string: "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-hist-90d.xml")!)
            .replacingOccurrences(of: "\"", with: "'")
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "Europe/Berlin")
        var out: [(Date, [String: Double])] = []
        for block in xml.components(separatedBy: "<Cube time=").dropFirst() {
            let dateStr = String(block.dropFirst().prefix(10))
            guard let date = f.date(from: dateStr) else { continue }
            var rates: [String: Double] = ["EUR": 1]
            for part in block.components(separatedBy: "currency='").dropFirst() {
                let code = String(part.prefix(3))
                if let r = part.range(of: "rate='"), let end = part[r.upperBound...].firstIndex(of: "'"),
                   let v = Double(part[r.upperBound..<end]) { rates[code] = v }
            }
            out.append((date, rates))
        }
        out.sort { $0.0 < $1.0 }
        guard !out.isEmpty else { throw URLError(.cannotParseResponse) }
        cache.mutate { $0 = (Date(), out) }
        return out
    }

    /// Einheiten `code` pro 1 EUR (neuester Referenzkurs)
    static func rate(_ code: String) async -> Double? {
        try? await days().last?.1[code.uppercased()]
    }

    /// Betrag umrechnen (GBp/ZAc/ILA = Hundertstel); nil = Kurs fehlt
    static func convert(_ v: Double, _ from: String, _ to: String) async -> Double? {
        func norm(_ c: String) -> (String, Double) {
            switch c { case "GBp", "GBX": return ("GBP", 0.01); case "ZAc", "ZAC": return ("ZAR", 0.01)
            case "ILA": return ("ILS", 0.01); default: return (c.uppercased(), 1) }
        }
        let (f, fm) = norm(from), (t, tm) = norm(to)
        if f == t { return v * fm / tm }
        guard let d = try? await days().last?.1, let rf = d[f], let rt = d[t], rf > 0 else { return nil }
        return v * fm / rf * rt / tm
    }
}
