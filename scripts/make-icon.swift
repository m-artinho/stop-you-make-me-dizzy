// Draws the app icon: a dark rounded tile with the same red edge glow the app shows,
// and a white tortoise in the middle. Run: ./scripts/make-icon.sh
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
let size = 1024

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Apple's macOS icon grid: 824pt tile inside a 1024 canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

// Drop shadow under the tile.
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
NSColor.black.setFill()
shape.fill()
NSGraphicsContext.restoreGraphicsState()

// Background.
NSGradient(starting: NSColor(srgbRed: 0.23, green: 0.23, blue: 0.26, alpha: 1),
           ending: NSColor(srgbRed: 0.09, green: 0.09, blue: 0.11, alpha: 1))!
    .draw(in: shape, angle: -90)

// Red inner glow: many soft strokes clipped to the tile, then one crisp edge line.
NSGraphicsContext.saveGraphicsState()
shape.addClip()
let red = NSColor(srgbRed: 1.0, green: 0.23, blue: 0.19, alpha: 1)
for i in 0..<18 {
    let width = CGFloat(150 - i * 8)
    red.withAlphaComponent(0.035).setStroke()
    shape.lineWidth = width
    shape.stroke()
}
red.withAlphaComponent(0.9).setStroke()
shape.lineWidth = 16
shape.stroke()
NSGraphicsContext.restoreGraphicsState()

// Tortoise.
let config = NSImage.SymbolConfiguration(pointSize: 400, weight: .regular)
    .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
if let turtle = NSImage(systemSymbolName: "tortoise.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(config) {
    let s = turtle.size
    let scale = 560 / max(s.width, s.height)
    let w = s.width * scale, h = s.height * scale
    turtle.draw(in: NSRect(x: (CGFloat(size) - w) / 2, y: (CGFloat(size) - h) / 2 - 10, width: w, height: h))
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
