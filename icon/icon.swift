// Erzeugt das App-Icon (1024 px PNG). Aufruf: swift icon/icon.swift <ausgabe.png>
// Idee: eine steigende Kurslinie mit Punkt am aktuellen Kurs. Der alte Vogel liegt in docs/archive/icon-vogel/.
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r/255, green: g/255, blue: b/255, alpha: a)
}

// Kurslinie (Ursprung unten links); dieselben Punkte nutzt ChartIcon in App.swift, dort verkleinert
let pts: [NSPoint] = [.init(x: 232, y: 372), .init(x: 396, y: 520), .init(x: 548, y: 418), .init(x: 776, y: 676)]

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!

let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
ctx.saveGraphicsState()
let shadow = NSShadow(); shadow.shadowColor = rgb(0, 0, 0, 0.28); shadow.shadowBlurRadius = 22; shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set(); rgb(10, 92, 230).setFill(); tile.fill()
ctx.restoreGraphicsState()
NSGradient(starting: rgb(48, 148, 255), ending: rgb(0, 78, 214))!.draw(in: tile, angle: -90)

// Zarte Fläche unter der Linie
ctx.saveGraphicsState(); tile.addClip()
let area = NSBezierPath(); area.move(to: NSPoint(x: pts[0].x, y: 100))
pts.forEach { area.line(to: $0) }
area.line(to: NSPoint(x: pts.last!.x, y: 100)); area.close()
NSGradient(starting: rgb(255, 255, 255, 0.24), ending: rgb(255, 255, 255, 0))!.draw(in: area, angle: -90)
ctx.restoreGraphicsState()

let line = NSBezierPath(); line.move(to: pts[0]); pts.dropFirst().forEach { line.line(to: $0) }
line.lineWidth = 60; line.lineCapStyle = .round; line.lineJoinStyle = .round
NSColor.white.setStroke(); line.stroke()
let e = pts.last!
NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: e.x - 62, y: e.y - 62, width: 124, height: 124)).fill()

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
