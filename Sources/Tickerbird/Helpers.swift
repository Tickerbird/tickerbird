import Foundation

// Pure helpers without UI, checked by Tests/main.swift (./test.sh)

/// New list width after dragging by dx (> 0 = right). keepTotal: the sidebar takes the rest (380…1000).
func splitList(_ l: Double, _ s: Double, dx: Double, keepTotal: Bool) -> Double {
    var lo = 340.0, hi = 560.0
    if keepTotal { lo = max(lo, l + s - 1000); hi = min(hi, l + s - 380) }
    return lo <= hi ? min(max(l - dx, lo), hi) : l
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

/// Neueste zuerst, nichts älter als `days` Tage, höchstens `limit`. Erst sortieren, dann kürzen.
func newest<T>(_ list: [T], _ date: KeyPath<T, Date>, days: Double, limit: Int) -> [T] {
    let from = Date().addingTimeInterval(-days * 86400)
    return Array(list.filter { $0[keyPath: date] > from }.sorted { $0[keyPath: date] > $1[keyPath: date] }.prefix(limit))
}

/// Nennt der Text den Namen als ganzes Wort? („SAP“ nicht in „Sapporo“)
func mentions(_ text: String, _ name: String) -> Bool {
    !name.isEmpty && text.range(of: "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: name) + "(?![\\p{L}\\p{N}])",
                                options: [.regularExpression, .caseInsensitive]) != nil
}

/// Einträge, deren Titel noch nie da war und die höchstens 2 Stunden alt sind. Der erste Aufruf (seen = nil) merkt sich nur.
func firstSeen<T>(_ list: [T], _ title: KeyPath<T, String>, _ date: KeyPath<T, Date>, seen: inout Set<String>?) -> [T] {
    let first = seen == nil
    var known = seen ?? []
    let new = list.filter { known.insert($0[keyPath: title].lowercased()).inserted && $0[keyPath: date].timeIntervalSinceNow > -7200 }
    seen = known
    return first ? [] : new
}

/// Speed (points per second) when dragging near an edge: negative = to the start, positive = to the end, 0 = not at an edge
func edgeSpeed(_ p: Double, _ lo: Double, _ hi: Double) -> Double {
    let zone = min(36, (hi - lo) / 4)
    guard zone > 0 else { return 0 }
    if p < lo + zone { return -900 * min(1, (lo + zone - p) / zone) }
    if p > hi - zone { return 900 * min(1, (p - hi + zone) / zone) }
    return 0
}
