import Foundation
// Checks for the pure helpers. Run: ./test.sh
var failed = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failed += 1; print("FAIL line \(line): \(what)") }
}
check(parseNumber("1.234,56") == 1234.56, "German number")
check(parseNumber("1,234.56") == 1234.56, "English number")
check(parseNumber("12,5") == 12.5, "comma")
check(parseNumber(" 7 ") == 7, "spaces")
check(parseNumber("abc") == nil, "text")
check(splitList(400, 600, dx: -1000, keepTotal: false) == 560, "list max")
check(splitList(400, 600, dx: 1000, keepTotal: false) == 340, "list min")
check(splitList(400, 400, dx: -1000, keepTotal: true) == 420, "sidebar min 380")
let ages: [Double] = [30, 1, 200, 5]   // hours, in Google's order
let dates = ages.map { Date().addingTimeInterval(-$0 * 3600) }
check(newest(dates, \.self, days: 7, limit: 2) == [dates[1], dates[3]], "sort by time first, then cut")
check(newest(dates, \.self, days: 7, limit: 9).count == 3, "drop old headlines")
check(mentions("SAP-Aktie steigt", "SAP") && !mentions("Sapporo grows", "SAP") && !mentions("x", ""), "name as a whole word")
struct N { var t: String, d: Date }
var seen: Set<String>?
let now = Date(), old = now.addingTimeInterval(-3 * 3600)
check(firstSeen([N(t: "A", d: now)], \.t, \.d, seen: &seen).isEmpty, "first load reports nothing")
check(firstSeen([N(t: "a", d: now), N(t: "B", d: now), N(t: "C", d: old)], \.t, \.d, seen: &seen).map(\.t) == ["B"], "only new, recent headlines")
check(firstSeen([N(t: "B", d: now)], \.t, \.d, seen: &seen).isEmpty, "nothing twice")
check(edgeSpeed(200, 0, 400) == 0, "middle does not scroll")
check(edgeSpeed(18, 0, 400) == -450 && edgeSpeed(-50, 0, 400) == -900, "top edge scrolls up, capped")
check(edgeSpeed(400, 0, 400) == 900 && edgeSpeed(5, 0, 0) == 0, "bottom edge scrolls down, empty list does not")
print(failed == 0 ? "All checks passed" : "\(failed) check(s) failed")
if failed > 0 { exit(1) }
