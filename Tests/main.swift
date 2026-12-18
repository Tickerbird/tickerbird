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
print(failed == 0 ? "All checks passed" : "\(failed) check(s) failed")
if failed > 0 { exit(1) }
