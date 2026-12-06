// Draws the app icon and writes it as a 1024 px PNG: swift make-icon.swift out.png
// make-icon.sh turns that PNG into AppIcon.icns.
import AppKit

let size = 1024.0
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0)!
bitmap.size = NSSize(width: size, height: size)

/// The memory chip in white, with a bite taken out of its top right corner.
func bittenChip(side: Double) -> NSImage {
    let configuration = NSImage.SymbolConfiguration(pointSize: side, weight: .medium)
        .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
    let symbol = NSImage(systemSymbolName: "memorychip.fill", accessibilityDescription: nil)!
        .withSymbolConfiguration(configuration)!
    let scale = min(side / symbol.size.width, side / symbol.size.height)
    let drawn = NSSize(width: symbol.size.width * scale, height: symbol.size.height * scale)

    return NSImage(size: NSSize(width: side, height: side), flipped: false) { bounds in
        let frame = NSRect(
            x: (side - drawn.width) / 2, y: (side - drawn.height) / 2,
            width: drawn.width, height: drawn.height)
        symbol.draw(in: frame)

        NSGraphicsContext.current!.compositingOperation = .destinationOut
        // Positions are fractions of the square, measured from its bottom left corner.
        let bites: [(x: Double, y: Double, radius: Double)] = [
            (0.93, 0.79, 0.20), (0.71, 0.82, 0.085), (0.95, 0.56, 0.085),
        ]
        for bite in bites {
            let radius = bite.radius * side
            let center = NSPoint(x: bite.x * side, y: bite.y * side)
            NSBezierPath(ovalIn: NSRect(
                x: center.x - radius, y: center.y - radius,
                width: radius * 2, height: radius * 2)).fill()
        }
        _ = bounds
        return true
    }
}

NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

// Standard macOS icon plate: 824 px rounded square centred on the 1024 px canvas.
let plate = NSRect(x: 100, y: 100, width: 824, height: 824)
let platePath = NSBezierPath(roundedRect: plate, xRadius: 185, yRadius: 185)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.shadowBlurRadius = 20
shadow.set()
NSColor.black.setFill()
platePath.fill()
NSGraphicsContext.restoreGraphicsState()

NSGradient(
    starting: NSColor(srgbRed: 0.30, green: 0.62, blue: 1.00, alpha: 1),
    ending: NSColor(srgbRed: 0.33, green: 0.16, blue: 0.86, alpha: 1))!
    .draw(in: platePath, angle: -60)

let chipSide = 560.0
bittenChip(side: chipSide).draw(in: NSRect(
    x: (size - chipSide) / 2, y: (size - chipSide) / 2, width: chipSide, height: chipSide))

NSGraphicsContext.current = nil
try bitmap.representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
