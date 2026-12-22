import SwiftUI
import AppKit
import UserNotifications

@main
struct TickerbirdApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store.shared

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView().environmentObject(store)
        } label: {
            if let text = store.menuBarText {
                HStack(spacing: 4) {
                    Image(nsImage: ChartIcon.image)
                    Text(text).monospacedDigit()
                }
            } else {
                Image(nsImage: ChartIcon.image)
            }
        }
        .menuBarExtraStyle(.window)
    }
}

enum Links {
    static func openStocks(_ symbol: String? = nil) {
        if let symbol, let s = symbol.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let url = URL(string: "stocks://?symbol=\(s)") {
            NSWorkspace.shared.open(url)
            return
        }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.stocks") {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
    }
}

enum Fmt {
    static func number(_ v: Double, digits: Int = 2) -> String {
        v.formatted(.number.precision(.fractionLength(digits)).locale(L.locale))
    }

    /// Betrag mit Währungszeichen; GBp (Pence) wird als Pence angezeigt
    static func price(_ v: Double, _ currency: String, signed: Bool = false) -> String {
        let digits = abs(v) < 10 && v != 0 ? 3 : 2
        let sign = signed && v >= 0 ? "+" : ""
        if currency == "GBp" || currency.isEmpty || currency.count != 3 {
            return sign + number(v, digits: digits) + (currency.isEmpty ? "" : " " + currency)
        }
        return sign + v.formatted(.currency(code: currency).precision(.fractionLength(digits)).locale(L.locale))
    }

    static func big(_ v: Double) -> String {
        let de = L.lang == "de"
        switch abs(v) {
        case 1e12...: return number(v / 1e12) + (de ? " Bio." : "T")
        case 1e9...: return number(v / 1e9) + (de ? " Mrd." : "B")
        case 1e6...: return number(v / 1e6) + (de ? " Mio." : "M")
        case 1e3...: return number(v / 1e3) + (de ? " Tsd." : "K")
        default: return number(v, digits: 0)
        }
    }

    static func percent(_ v: Double) -> String { (v >= 0 ? "+" : "") + number(v) + (L.lang == "de" ? " %" : "%") }

    static func shares(_ v: Double) -> String { number(v, digits: v.rounded() == v ? 0 : 3) }
}

extension Color {
    static let up = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let down = Color(red: 0.95, green: 0.27, blue: 0.23)
    static func trend(_ v: Double) -> Color { v >= 0 ? .up : .down }
}

// MARK: Fensterposition

/// Hält das Menüleisten-Fenster rechts oben verankert und unter der Menüleiste.
/// Die Größe bestimmt SwiftUI (fließend animiert); hier wird nur die Position nachgeführt,
/// damit das Fenster nach links wächst statt sich neu zu zentrieren – auch in Vollbild-Spaces.
struct WindowAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> AnchorView { AnchorView() }
    func updateNSView(_ view: AnchorView, context: Context) {}
}

final class AnchorView: NSView {
    /// Das Menüleisten-Fenster (für Größenwechsel in einem Schritt)
    static weak var current: AnchorView?

    /// Neue Inhaltsgröße sofort setzen, rechts oben verankert – kein Zwischenbild, kein Springen
    static func resize(to size: CGSize) {
        guard let v = current, let w = v.window else { return }
        let content = w.contentRect(forFrameRect: w.frame)
        guard abs(content.width - size.width) > 0.5 || abs(content.height - size.height) > 0.5 else { return }
        let target = w.frameRect(forContentRect: CGRect(origin: .zero, size: size))
        let right = v.anchorRight ?? w.frame.maxX, top = v.anchorTop ?? w.frame.maxY
        v.adjusting = true
        w.setFrame(v.onScreen(NSRect(x: right - target.width, y: top - target.height, width: target.width, height: target.height)),
                   display: true, animate: false)
        v.adjusting = false
    }

    private var anchorRight: CGFloat?
    private var anchorTop: CGFloat?
    private var adjusting = false
    private var observers: [NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let w = window else { return }
        AnchorView.current = self
        // Auch über Vollbild-Apps erscheinen, ohne den Space zu wechseln
        w.collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: w, queue: .main) { [weak self] _ in
            self?.capture()
        })
        observers.append(nc.addObserver(forName: NSWindow.didResizeNotification, object: w, queue: .main) { [weak self] _ in
            self?.fix()
        })
        observers.append(nc.addObserver(forName: NSWindow.didMoveNotification, object: w, queue: .main) { [weak self] _ in
            self?.fix()
        })
        observers.append(nc.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: .main) { [weak self] _ in
            self?.anchorRight = nil
            self?.anchorTop = nil
        })
        capture()
    }

    /// Rahmen vollständig in den sichtbaren Bereich schieben (nie über Rand, Menüleiste oder Dock)
    fileprivate func onScreen(_ r: NSRect) -> NSRect {
        guard let screen = window?.screen ?? NSScreen.main else { return r }
        let v = screen.visibleFrame.insetBy(dx: 6, dy: 4)
        var r = r
        r.origin.x = min(max(r.origin.x, v.minX), v.maxX - r.width)
        r.origin.y = min(max(r.origin.y, v.minY), v.maxY - r.height)
        return r
    }

    private func capture() {
        guard let w = window, let screen = w.screen ?? NSScreen.main else { return }
        let menuBar = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
        anchorRight = min(w.frame.maxX, screen.frame.maxX - 6)
        anchorTop = min(w.frame.maxY, screen.frame.maxY - menuBar - 4)
        fix()
    }

    private func fix() {
        guard !adjusting, let w = window, let right = anchorRight, let top = anchorTop,
              let screen = w.screen ?? NSScreen.main else { return }
        _ = screen
        let origin = onScreen(NSRect(x: right - w.frame.width, y: top - w.frame.height,
                                     width: w.frame.width, height: w.frame.height)).origin
        guard abs(origin.x - w.frame.origin.x) > 0.5 || abs(origin.y - w.frame.origin.y) > 0.5 else { return }
        adjusting = true
        w.setFrameOrigin(origin)
        adjusting = false
    }
}

/// Apple-typischer Schaltflächenstil: randlos, mit Hover- und Klick-Hintergrund
struct HoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverBody(configuration: configuration)
    }

    private struct HoverBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .padding(.horizontal, 7).padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.18 : hover ? 0.1 : 0))
                )
                .contentShape(RoundedRectangle(cornerRadius: 6))
                .opacity(enabled ? 1 : 0.4)
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.12), value: hover)
        }
    }
}

/// Hover-Hintergrund für Elemente ohne ButtonStyle (z. B. Menüs)
struct HoverBackground: ViewModifier {
    @State private var hover = false
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hover ? 0.1 : 0)))
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.12), value: hover)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor in await NewsStore.shared.watch(Store.shared) }
        // Datei-Drop auf das Menüleisten-Symbol ermöglichen (Symbol erscheint erst kurz nach dem Start)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            StatusDrop.install()
            // Erster Start: Fenster mit der Einführung gleich aufklappen
            if !UserDefaults.standard.bool(forKey: "introDone") { HotKey.toggleMenuBarWindow() }
        }
    }

    /// Klick auf eine Nachrichten-Mitteilung: Artikel öffnen, bei mehreren das Fenster
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if let link = response.notification.request.content.userInfo["link"] as? String {
            if let u = URL(string: link), ["https", "http"].contains(u.scheme) { NSWorkspace.shared.open(u) }
            else { DispatchQueue.main.async { HotKey.toggleMenuBarWindow() } }
        }
        done()
    }

    /// App erneut geöffnet (Launchpad, Finder), während sie läuft: Fenster aufklappen
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        HotKey.toggleMenuBarWindow()
        return false
    }

    /// Datei auf das App-Symbol gezogen oder „Öffnen mit → Tickerbird“
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in Store.shared.importFiles(urls) }
    }
}

/// Unsichtbare Ablagefläche über dem Menüleisten-Symbol (Klicks gehen durch)
final class StatusDrop: NSView {
    static func install() {
        guard let button = HotKey.statusButton(), !button.subviews.contains(where: { $0 is StatusDrop }) else { return }
        let v = StatusDrop(frame: button.bounds)
        v.autoresizingMask = [.width, .height]
        v.registerForDraggedTypes([.fileURL])
        button.addSubview(v)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func urls(_ info: NSDraggingInfo) -> [URL] {
        let opts: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let list = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: opts) as? [URL] ?? []
        return list.filter { ["csv", "txt", "json"].contains($0.pathExtension.lowercased()) }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !urls(sender).isEmpty else { return [] }
        (superview as? NSButton)?.highlight(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { (superview as? NSButton)?.highlight(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        (superview as? NSButton)?.highlight(false)
        let list = urls(sender)
        guard !list.isEmpty else { return false }
        Task { @MainActor in
            Store.shared.importFiles(list)
            HotKey.toggleMenuBarWindow()   // Ergebnis gleich zeigen
        }
        return true
    }
}

/// Menüleisten-Symbol: dieselbe Kurslinie wie im App-Icon (Resources/icon.swift), auf 18 pt Breite verkleinert.
enum ChartIcon {
    static let image: NSImage = {
        let img = NSImage(size: NSSize(width: 20, height: 15), flipped: false) { _ in
            let k: CGFloat = 15.0 / 544
            func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: 1.6 + (x - 232) * k, y: 2.6 + (y - 372) * k) }
            let line = NSBezierPath()
            line.move(to: pt(232, 372)); line.line(to: pt(396, 520)); line.line(to: pt(548, 418)); line.line(to: pt(776, 676))
            line.lineWidth = 1.8; line.lineCapStyle = .round; line.lineJoinStyle = .round
            NSColor.black.setStroke(); line.stroke()
            let e = pt(776, 676)
            NSColor.black.setFill(); NSBezierPath(ovalIn: NSRect(x: e.x - 2.1, y: e.y - 2.1, width: 4.2, height: 4.2)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }()
}

// MARK: Größe ändern am Fensterrand

/// Unsichtbarer Rand links und unten wie bei normalen Mac-Fenstern: Mauszeiger wird Doppelpfeil, Ziehen ändert die Größe.
/// Rechnet in Bildschirmpunkten (das Fenster wächst nach links/unten, rechts oben bleibt fest) → kein Ruckeln,
/// und reine AppKit-Mausereignisse funktionieren auch über Vollbild-Apps.
struct ResizeEdges: NSViewRepresentable {
    /// Wachstum: width > 0 = nach links gezogen, height > 0 = nach unten gezogen
    var onDrag: (CGSize) -> Void
    var onEnd: () -> Void
    func makeNSView(context: Context) -> ResizeEdgeView { ResizeEdgeView() }
    func updateNSView(_ v: ResizeEdgeView, context: Context) { v.onDrag = onDrag; v.onEnd = onEnd }
}

final class ResizeEdgeView: NSView {
    var onDrag: (CGSize) -> Void = { _ in }
    var onEnd: () -> Void = {}
    private let band: CGFloat = 6
    private var start: NSPoint?
    private var zone: (h: Bool, v: Bool) = (false, false)

    override var isFlipped: Bool { true }

    private func zoneAt(_ p: NSPoint) -> (h: Bool, v: Bool) {
        let corner = band * 3   // Ecke großzügig: beide Richtungen
        let left = p.x <= band || (p.y >= bounds.height - band && p.x <= corner)
        let bottom = p.y >= bounds.height - band || (p.x <= band && p.y >= bounds.height - corner)
        return (left, bottom)
    }

    private func cursor(_ z: (h: Bool, v: Bool)) -> NSCursor {
        if #available(macOS 15.0, *) {
            if z.h && z.v { return .frameResize(position: .bottomLeft, directions: .all) }
            return z.h ? .frameResize(position: .left, directions: .all) : .frameResize(position: .bottom, directions: .all)
        }
        return z.h && !z.v ? .resizeLeftRight : .resizeUpDown
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        let z = zoneAt(p)
        return bounds.contains(p) && (z.h || z.v) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with e: NSEvent) {
        guard start == nil else { return }
        let z = zoneAt(convert(e.locationInWindow, from: nil))
        if z.h || z.v { cursor(z).set() }
    }

    override func mouseExited(with e: NSEvent) { if start == nil { NSCursor.arrow.set() } }

    override func mouseDown(with e: NSEvent) {
        zone = zoneAt(convert(e.locationInWindow, from: nil))
        start = NSEvent.mouseLocation
        cursor(zone).set()
    }

    override func mouseDragged(with e: NSEvent) {
        guard let s = start else { return }
        let m = NSEvent.mouseLocation
        onDrag(CGSize(width: zone.h ? s.x - m.x : 0, height: zone.v ? s.y - m.y : 0))
        cursor(zone).set()
    }

    override func mouseUp(with e: NSEvent) {
        start = nil
        onEnd()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
