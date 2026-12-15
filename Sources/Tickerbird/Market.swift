import Foundation

enum MarketState { case pre, open, post, closed }

struct Quote {
    var price: Double
    var previousClose: Double
    var currency: String
    var name: String?
    var closes: [Double]
    var state: MarketState = .closed
    var type: String = ""
    var time: Date? = nil
    /// Selbst eingetragener Kurs (ggf. mit Referenz fortgeschrieben)
    var estimated = false

    var change: Double { price - previousClose }
    var changePercent: Double { previousClose == 0 ? 0 : change / previousClose * 100 }
}

struct SearchResult: Identifiable, Hashable {
    var id: String { symbol }
    let symbol: String
    let name: String
    let type: String
    let exchange: String
}

/// Kursquelle: Yahoo Finance. Währungen: EZB.
enum Market {
    /// Letztes Problem mit der Datenquelle (nil = alles gut)
    static let issue = Locked<MarketError?>(nil)
    private static let spark = Locked<[String: (day: String, values: [Double], times: [Date])]>([:])

    // MARK: Kurs

    static func quote(_ symbol: String) async throws -> Quote {
        do { var q = try await Yahoo.quote(symbol); issue.mutate { $0 = nil }; q.closes = appendSpark(symbol, q); return q }
        catch let e as MarketError { if e == .sourceBusy { issue.mutate { $0 = e } }; throw e }
    }

    /// Tagesverlauf für Mini-Grafik und 1T-Chart: lokal gesammelt (kostet keine Abfragen)
    private static func appendSpark(_ s: String, _ q: Quote) -> [Double] {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        let day = f.string(from: Date())
        return spark.mutate { d in
            var e = d[s] ?? (day, [], [])
            if e.day != day { e = (day, [], []) }
            if !q.closes.isEmpty && e.values.count < q.closes.count { e.values = q.closes; e.times = [] }
            if e.values.isEmpty { e.values = [q.previousClose]; e.times = [] }
            if e.values.last != q.price { e.values.append(q.price); e.times.append(Date()) }
            if e.values.count > 300 { e.values.removeFirst(e.values.count - 300) }
            if e.times.count > 300 { e.times.removeFirst(e.times.count - 300) }
            d[s] = e
            return e.values
        }
    }

    /// Vor-/nachbörsliche Kurse liefern die unterstützten Quellen nicht
    static func extendedPrice(_ symbol: String) async -> Double? { nil }

    // MARK: Suche (Name, Kürzel oder ISIN)

    static func search(_ text: String) async throws -> [SearchResult] {
        return try await Yahoo.search(text)
    }

    // MARK: Verlauf

    static func history(_ symbol: String, range: String, interval: String) async throws -> History {
        var h = try await Yahoo.history(symbol, range: range, interval: interval)
        if range == "1d", let last = h.points.last {
            let cal = Calendar.current
            h.points = h.points.filter { cal.isDate($0.date, inSameDayAs: last.date) }
                .enumerated().map { PricePoint(id: $0.offset, date: $0.element.date, close: $0.element.close) }
        }
        return h
    }

    // MARK: Kennzahlen (im Format {modul: {feld: {raw: Wert}}})

    static func summary(_ symbol: String) async throws -> [String: Any] {
        return try await Yahoo.summary(symbol)
    }
}

// MARK: - Verlauf & Statistiken

enum ChartRange: String, CaseIterable, Identifiable {
    case day = "1T", week = "1W", month = "1M", year = "1J", max = "Max"
    var id: String { rawValue }
    var label: String { L.lang == "de" ? rawValue : ["1T": "1D", "1J": "1Y"][rawValue] ?? rawValue }
    var query: (range: String, interval: String) {
        switch self {
        case .day: return ("1d", "5m")
        case .week: return ("5d", "30m")
        case .month: return ("1mo", "1d")
        case .year: return ("1y", "1d")
        case .max: return ("max", "1mo")
        }
    }
}

struct PricePoint: Identifiable {
    let id: Int
    let date: Date
    let close: Double
}

struct History {
    var points: [PricePoint]
    var previousClose: Double?
    var meta: [String: Any]
}

struct Stat: Identifiable {
    var id: String { label }
    let label: String
    let value: String
}

struct Stats {
    var info: [Stat] = []
    var about: String?
    var sector: String?
}
