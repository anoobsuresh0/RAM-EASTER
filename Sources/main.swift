import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let panelItem = NSMenuItem()
    private let loginItem = NSMenuItem(title: "Start at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "memorychip", accessibilityDescription: "Memory")
            button.imagePosition = .imageLeading
        }

        menu.delegate = self
        menu.addItem(panelItem)
        menu.addItem(.separator())
        let activityMonitor = NSMenuItem(
            title: "Open Activity Monitor", action: #selector(openActivityMonitor), keyEquivalent: "")
        activityMonitor.target = self
        menu.addItem(activityMonitor)
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit RAM Eater", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        refreshTitle()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.refreshTitle() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Runs each time the menu opens, so the app list is measured only on demand.
    func menuNeedsUpdate(_ menu: NSMenu) {
        panelItem.view = PanelView(memory: Memory.system(), apps: Memory.apps())
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        refreshTitle()
    }

    private func refreshTitle() {
        guard let button = statusItem.button else { return }
        let memory = Memory.system()
        let tint: NSColor?
        switch memory.pressureLevel {
        case 4: tint = .systemRed
        case 2: tint = .systemOrange
        default: tint = nil
        }
        var attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        ]
        if let tint { attributes[.foregroundColor] = tint }
        let percent = Int((memory.usedFraction * 100).rounded())
        button.attributedTitle = NSAttributedString(string: " \(percent)%", attributes: attributes)
        // The symbol carries its own colour: contentTintColor draws the whole item black on macOS 26.
        let symbol = NSImage(systemSymbolName: "memorychip", accessibilityDescription: "Memory")
        if let tint {
            button.image = symbol?.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [tint]))
        } else {
            button.image = symbol
        }
    }

    @objc private func openActivityMonitor() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change the Start at Login setting"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}

// MARK: - Command-line checks (no menu bar item)

private func printDump() {
    let memory = Memory.system()
    let apps = Memory.apps()
    let visible = Memory.visible(apps)
    print("Used \(Memory.format(memory.used)) of \(Memory.format(memory.total)) "
        + "(\(Int((memory.usedFraction * 100).rounded()))%)  Pressure: \(memory.pressureName)")
    print("Apps \(Memory.format(memory.app))  System \(Memory.format(memory.wired))  "
        + "Compressed \(Memory.format(memory.compressed))  Swap \(Memory.format(memory.swapUsed))")
    print(visible.allOverThreshold ? "-- shown: apps over threshold" : "-- shown: top apps (few over threshold)")
    for app in visible.rows {
        print("  \(Memory.format(app.bytes))\t\(app.processCount) procs\t\(app.name)")
    }
    print("-- hidden (next 10)")
    for app in apps.dropFirst(visible.rows.count).prefix(10) {
        print("  \(Memory.format(app.bytes))\t\(app.processCount) procs\t\(app.name)\t\(app.iconPath)")
    }
}

private func writeSnapshot(to path: String, dark: Bool) {
    _ = NSApplication.shared
    let view = PanelView(memory: Memory.system(), apps: Memory.apps())
    view.drawsBackground = true
    view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
    do {
        try png.write(to: URL(fileURLWithPath: path))
    } catch {
        FileHandle.standardError.write(Data("snapshot failed: \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}

let arguments = CommandLine.arguments
if arguments.contains("--dump") {
    printDump()
    exit(0)
}
if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
    writeSnapshot(to: arguments[index + 1], dark: arguments.contains("--dark"))
    exit(0)
}

// One menu bar item is enough: a second launch exits.
if let bundleID = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).count > 1 {
    exit(0)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
