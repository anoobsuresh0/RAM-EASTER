import AppKit

/// The whole dropdown content, drawn by hand: totals on top, one row per app below.
final class PanelView: NSView {
    private static let width: CGFloat = 340
    private static let padding: CGFloat = 16
    private static let headerHeight: CGFloat = 118
    private static let rowHeight: CGFloat = 30
    private static let bottomPadding: CGFloat = 8

    private static var iconCache: [String: NSImage] = [:]

    private let memory: SystemMemory
    private let rows: [AppUsage]
    private let allOverThreshold: Bool
    /// Paints an opaque background; only needed when rendering outside a menu.
    var drawsBackground = false

    init(memory: SystemMemory, apps: [AppUsage]) {
        self.memory = memory
        let visible = Memory.visible(apps)
        self.rows = visible.rows
        self.allOverThreshold = visible.allOverThreshold
        let height = Self.headerHeight + CGFloat(visible.rows.count) * Self.rowHeight + Self.bottomPadding
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: height))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        if drawsBackground {
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()
        }
        let left = Self.padding
        let right = bounds.width - Self.padding
        let contentWidth = right - left

        // Totals
        text("Memory", at: NSPoint(x: left, y: 10), font: .systemFont(ofSize: 13, weight: .semibold))
        let totalText = "\(Memory.format(memory.used)) of \(Memory.format(memory.total))"
        text(totalText, rightEdge: right, y: 10, font: .monospacedDigitSystemFont(ofSize: 13, weight: .regular))

        // Stacked bar: apps, system, compressed, then free space
        let barRect = NSRect(x: left, y: 34, width: contentWidth, height: 8)
        let segments: [(UInt64, NSColor)] = [
            (memory.app, .systemBlue), (memory.wired, .systemOrange), (memory.compressed, .systemPurple),
        ]
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: barRect, xRadius: 4, yRadius: 4).addClip()
        NSColor.quaternaryLabelColor.setFill()
        barRect.fill()
        var x = barRect.minX
        for (bytes, color) in segments where memory.total > 0 {
            let segmentWidth = contentWidth * CGFloat(Double(bytes) / Double(memory.total))
            color.setFill()
            NSRect(x: x, y: barRect.minY, width: segmentWidth, height: barRect.height).fill()
            x += segmentWidth
        }
        NSGraphicsContext.restoreGraphicsState()

        // Legend
        let legend: [(String, UInt64, NSColor)] = [
            ("Apps", memory.app, .systemBlue),
            ("System", memory.wired, .systemOrange),
            ("Compressed", memory.compressed, .systemPurple),
        ]
        var legendX = left
        for (label, bytes, color) in legend {
            dot(color, at: NSPoint(x: legendX, y: 55))
            let width = text("\(label) \(Memory.format(bytes))", at: NSPoint(x: legendX + 11, y: 51),
                             font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
            legendX += 11 + width + 12
        }

        // Pressure and swap
        let pressureColor: NSColor
        switch memory.pressureLevel {
        case 4: pressureColor = .systemRed
        case 2: pressureColor = .systemOrange
        default: pressureColor = .systemGreen
        }
        dot(pressureColor, at: NSPoint(x: left, y: 75))
        text("Pressure: \(memory.pressureName)", at: NSPoint(x: left + 11, y: 71),
             font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
        text("Swap \(Memory.format(memory.swapUsed))", rightEdge: right, y: 71,
             font: .systemFont(ofSize: 11), color: .secondaryLabelColor)

        NSColor.separatorColor.setFill()
        NSRect(x: left, y: 92, width: contentWidth, height: 1).fill()

        let megabytes = Memory.threshold / 1_048_576
        text(allOverThreshold ? "APPS USING OVER \(megabytes) MB" : "TOP APPS BY MEMORY",
             at: NSPoint(x: left, y: 100), font: .systemFont(ofSize: 10, weight: .semibold),
             color: .tertiaryLabelColor)

        // App rows
        let largest = rows.first?.bytes ?? 1
        for (index, app) in rows.enumerated() {
            let y = Self.headerHeight + CGFloat(index) * Self.rowHeight
            icon(for: app).draw(in: NSRect(x: left, y: y + 5, width: 20, height: 20))

            let sizeFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            text(Memory.format(app.bytes), rightEdge: right, y: y + 7, font: sizeFont)

            let barWidth: CGFloat = 64
            let barX = right - 66 - barWidth
            let track = NSRect(x: barX, y: y + 12, width: barWidth, height: 6)
            NSColor.quaternaryLabelColor.setFill()
            NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3).fill()
            var fill = track
            fill.size.width = max(6, barWidth * CGFloat(Double(app.bytes) / Double(largest)))
            NSColor.systemBlue.setFill()
            NSBezierPath(roundedRect: fill, xRadius: 3, yRadius: 3).fill()

            let nameX = left + 28
            truncatedText(app.name, in: NSRect(x: nameX, y: y + 7, width: barX - nameX - 8, height: 18),
                          font: .systemFont(ofSize: 13))
        }
    }

    // MARK: - Drawing helpers

    private func icon(for app: AppUsage) -> NSImage {
        if let cached = Self.iconCache[app.iconPath] { return cached }
        let image = NSWorkspace.shared.icon(forFile: app.iconPath)
        Self.iconCache[app.iconPath] = image
        return image
    }

    private func dot(_ color: NSColor, at point: NSPoint) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: point.x, y: point.y, width: 7, height: 7)).fill()
    }

    @discardableResult
    private func text(_ string: String, at point: NSPoint, font: NSFont,
                      color: NSColor = .labelColor) -> CGFloat {
        let attributed = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        attributed.draw(at: point)
        return attributed.size().width
    }

    private func text(_ string: String, rightEdge: CGFloat, y: CGFloat, font: NSFont,
                      color: NSColor = .labelColor) {
        let attributed = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        attributed.draw(at: NSPoint(x: rightEdge - attributed.size().width, y: y))
    }

    private func truncatedText(_ string: String, in rect: NSRect, font: NSFont) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: string, attributes: [
            .font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
        ]).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}
