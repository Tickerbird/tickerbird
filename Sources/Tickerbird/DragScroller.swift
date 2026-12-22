import AppKit
import SwiftUI

/// Scrolls a list along when a row is dragged to its edge.
/// Measures the mouse inside the list content, so the offset stays right while scrolling.
@MainActor final class DragScroller {
    fileprivate weak var view: NSView?
    private let horizontal: Bool
    private var timer: Timer?
    private var start = 0.0
    private var last = 0.0     // time of the last frame: same speed even if drawing is slow
    private var free = false   // has left the edge once; otherwise grabbing the top row would scroll at once
    private var move: (CGFloat) -> Void = { _ in }

    init(horizontal: Bool) { self.horizontal = horizontal }

    /// Call on every movement; `move` gets the offset including the scrolled distance
    func drag(_ translation: CGSize, move: @escaping (CGFloat) -> Void) {
        let t = horizontal ? translation.width : translation.height
        guard let p = mouse() else { return move(t) }
        self.move = move
        if timer == nil {
            start = p - t
            free = false
            last = CACurrentMediaTime()
            let new = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
            RunLoop.main.add(new, forMode: .common)
            timer = new
        }
        move(p - start)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func mouse() -> Double? {
        guard let view, let w = view.window else { return nil }
        let p = view.convert(w.mouseLocationOutsideOfEventStream, from: nil)
        return horizontal ? p.x : p.y
    }

    private func tick() {
        guard NSEvent.pressedMouseButtons & 1 == 1, let p = mouse(), let view, let sv = view.enclosingScrollView else { return stop() }
        let time = CACurrentMediaTime(), dt = min(time - last, 0.1)
        last = time
        let clip = sv.contentView, seen = view.convert(clip.bounds, from: clip)
        let v = horizontal ? edgeSpeed(p, seen.minX, seen.maxX) : edgeSpeed(p, seen.minY, seen.maxY)
        if v == 0 { free = true }
        guard v != 0, free || v * (p - start) > 0 else { return }
        var b = clip.bounds
        let step = v * dt
        if horizontal { b.origin.x += step } else { b.origin.y += clip.isFlipped ? step : -step }
        let to = clip.constrainBoundsRect(b).origin
        guard to != clip.bounds.origin else { return }
        clip.scroll(to: to)
        sv.reflectScrolledClipView(clip)
        if let now = mouse() { move(now - start) }
    }
}

/// Invisible, behind the content of the ScrollView
struct DragScrollProbe: NSViewRepresentable {
    let scroller: DragScroller
    final class Probe: NSView { override var isFlipped: Bool { true } }
    func makeNSView(context: Context) -> NSView { let v = Probe(); scroller.view = v; return v }
    func updateNSView(_ v: NSView, context: Context) { scroller.view = v }
}
