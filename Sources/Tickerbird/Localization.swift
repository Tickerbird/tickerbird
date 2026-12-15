import Foundation

/// Laufzeit-Übersetzung. Schlüssel sind die englischen Texte (i18n/en.txt),
/// jede Sprache hat eine Datei i18n/<code>.txt mit derselben Zeilenreihenfolge.
/// Neue Sprache: Datei anlegen und hier in `languages` eintragen.
enum L {
    static let languages: [(code: String, name: String, locale: String)] = [
        ("en", "English", "en_US"), ("de", "Deutsch", "de_DE"), ("fr", "Français", "fr_FR"),
        ("es", "Español", "es_ES"), ("it", "Italiano", "it_IT"), ("pt", "Português", "pt_BR"),
        ("nl", "Nederlands", "nl_NL"), ("pl", "Polski", "pl_PL"), ("tr", "Türkçe", "tr_TR"),
        ("ru", "Русский", "ru_RU"), ("uk", "Українська", "uk_UA"), ("zh", "简体中文", "zh_CN"),
        ("ja", "日本語", "ja_JP"), ("ko", "한국어", "ko_KR"), ("ar", "العربية", "ar_SA"),
        ("hi", "हिन्दी", "hi_IN"),
    ]

    static var lang = "en" { didSet { table = load(lang) } }
    private(set) static var table: [String: String] = [:]

    static var locale: Locale {
        Locale(identifier: languages.first { $0.code == lang }?.locale ?? "en_US")
    }

    private static func lines(_ code: String) -> [String]? {
        guard let url = Bundle.main.url(forResource: code, withExtension: "txt", subdirectory: "i18n"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return text.components(separatedBy: "\n").map { $0.replacingOccurrences(of: "\\n", with: "\n") }
    }

    private static func load(_ code: String) -> [String: String] {
        guard code != "en", let keys = lines("en"), let values = lines(code) else { return [:] }
        var d: [String: String] = [:]
        for (k, v) in zip(keys, values) where !k.isEmpty && !v.isEmpty { d[k] = v }
        return d
    }
}

func t(_ s: String) -> String { L.table[s] ?? s }
