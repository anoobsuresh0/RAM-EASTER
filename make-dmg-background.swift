// Draws the installer window background: swift make-dmg-background.swift out.png scale
// The window is 660 x 400 points; dmg.sh places the app icon at (165, 185) and the
// Applications shortcut at (495, 185), measured from the top left.
import AppKit

let width = 660.0, height = 400.0
let scale = Double(CommandLine.arguments[2])!
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
bitmap.size = NSSize(width: width, height: height)
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

// Mid-tone, so Finder's icon labels stay readable in light mode (black) and dark mode (white).
NSGradient(
    starting: NSColor(srgbRed: 0.47, green: 0.51, blue: 0.64, alpha: 1),
    ending: NSColor(srgbRed: 0.38, green: 0.41, blue: 0.56, alpha: 1))!
    .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

func centred(_ text: String, y: Double, size: Double, weight: NSFont.Weight, alpha: Double) {
    let string = NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: NSColor.white.withAlphaComponent(alpha),
    ])
    string.draw(at: NSPoint(x: (width - string.size().width) / 2, y: y))
}
centred("Install RAM Eater", y: 322, size: 26, weight: .semibold, alpha: 1)
centred("Drag the app onto the Applications folder", y: 296, size: 14, weight: .regular, alpha: 0.85)

// Arrow from the app icon to the Applications folder. Icon centres sit 215 pt from the bottom.
let arrowY = 215.0
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 262, y: arrowY))
arrow.line(to: NSPoint(x: 392, y: arrowY))
arrow.move(to: NSPoint(x: 372, y: arrowY + 18))
arrow.line(to: NSPoint(x: 394, y: arrowY))
arrow.line(to: NSPoint(x: 372, y: arrowY - 18))
arrow.lineWidth = 7
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
NSColor.white.withAlphaComponent(0.9).setStroke()
arrow.stroke()

NSGraphicsContext.current = nil
try bitmap.representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
