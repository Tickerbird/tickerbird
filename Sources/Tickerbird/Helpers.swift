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
