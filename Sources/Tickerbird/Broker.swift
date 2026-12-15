import AppKit

/// Bekannte Broker: öffnet die offizielle Login-Seite im Standardbrowser
struct Broker: Identifiable, Hashable {
    let id: String
    let name: String
    let loginURL: URL

    static let all: [Broker] = [
        Broker(id: "tr", name: "Trade Republic", loginURL: URL(string: "https://app.traderepublic.com/login")!),
        Broker(id: "scalable", name: "Scalable Capital", loginURL: URL(string: "https://de.scalable.capital/login")!),
        Broker(id: "ing", name: "ING", loginURL: URL(string: "https://banking.ing.de/app/obligo")!),
        Broker(id: "comdirect", name: "comdirect", loginURL: URL(string: "https://kunde.comdirect.de/lp/wt/login")!),
        Broker(id: "flatex", name: "flatex", loginURL: URL(string: "https://konto.flatex.de/banking-flatex/loginFormAction.do")!),
    ]

    /// Öffnet die offizielle Login-Seite im Browser; das Tickerbird-Fenster klappt dafür zu,
    /// sonst läge der Browser unsichtbar dahinter
    @MainActor func open() {
        if NSApp.windows.contains(where: { $0.isVisible && $0.isKeyWindow }) { HotKey.toggleMenuBarWindow() }
        NSWorkspace.shared.open(loginURL)
    }
}
