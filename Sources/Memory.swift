import AppKit
import Darwin

// Private libsystem call, also used by Activity Monitor: returns the app that
// "owns" a helper process (for example Docker for its virtual machine).
@_silgen_name("responsibility_get_pid_responsible_for_pid")
private func responsiblePid(_ pid: pid_t) -> pid_t

struct SystemMemory {
    var total: UInt64 = 0
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var swapUsed: UInt64 = 0
    /// 1 normal, 2 warning, 4 critical.
    var pressureLevel: Int = 1

    var used: UInt64 { app + wired + compressed }
    var usedFraction: Double { total == 0 ? 0 : Double(used) / Double(total) }

    var pressureName: String {
        switch pressureLevel {
        case 4: return "Critical"
        case 2: return "Warning"
        default: return "Normal"
        }
    }
}

struct AppUsage {
    let name: String
    /// Path used to look up the icon: the .app bundle, or the executable.
    var iconPath: String
    var bytes: UInt64
    var processCount: Int
}

enum Memory {
    /// Apps below this are hidden unless too few apps cross it.
    static let threshold: UInt64 = 600 * 1024 * 1024
    static let minimumRows = 3
    static let maximumRows = 15

    static func system() -> SystemMemory {
        var result = SystemMemory()
        result.total = sysctlValue("hw.memsize", UInt64(0))
        result.pressureLevel = Int(sysctlValue("kern.memorystatus_vm_pressure_level", Int32(1)))
        result.swapUsed = sysctlValue("vm.swapusage", xsw_usage()).xsu_used

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let status = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return result }

        // Same breakdown as Activity Monitor: App Memory + Wired + Compressed.
        let page = UInt64(pageSize)
        let internalPages = UInt64(stats.internal_page_count)
        let purgeablePages = UInt64(stats.purgeable_count)
        result.app = (internalPages > purgeablePages ? internalPages - purgeablePages : 0) * page
        result.wired = UInt64(stats.wire_count) * page
        result.compressed = UInt64(stats.compressor_page_count) * page
        return result
    }

    /// Every app we are allowed to measure, largest first, helpers folded into their app.
    /// Processes owned by the system cannot be read without admin rights and are skipped.
    static func apps() -> [AppUsage] {
        var groups: [String: AppUsage] = [:]
        for pid in allPids() {
            guard let bytes = footprint(of: pid), bytes > 0, let path = path(of: pid) else { continue }
            let owner = owner(of: pid, path: path)
            // Keyed by name, so an app whose processes report different paths stays one row.
            if var existing = groups[owner.name] {
                existing.bytes += bytes
                existing.processCount += 1
                if !existing.iconPath.hasSuffix(".app"), owner.iconPath.hasSuffix(".app") {
                    existing.iconPath = owner.iconPath
                }
                groups[owner.name] = existing
            } else {
                groups[owner.name] = AppUsage(
                    name: owner.name, iconPath: owner.iconPath, bytes: bytes, processCount: 1)
            }
        }
        return groups.values.sorted { $0.bytes > $1.bytes }
    }

    /// Apps over the threshold, or the largest few when hardly any cross it.
    static func visible(_ all: [AppUsage]) -> (rows: [AppUsage], allOverThreshold: Bool) {
        let over = all.filter { $0.bytes >= threshold }
        if over.count >= minimumRows {
            return (Array(over.prefix(maximumRows)), true)
        }
        return (Array(all.prefix(minimumRows)), false)
    }

    static func format(_ bytes: UInt64) -> String {
        let gigabytes = Double(bytes) / 1_073_741_824
        if gigabytes >= 1 {
            return String(format: "%.1f GB", gigabytes)
        }
        return String(format: "%.0f MB", Double(bytes) / 1_048_576)
    }

    // MARK: - Process lookups

    private static let terminalApps: Set<String> = [
        "iTerm.app", "Terminal.app", "Warp.app", "Ghostty.app", "kitty.app",
        "Alacritty.app", "WezTerm.app", "Hyper.app",
    ]

    private static func owner(of pid: pid_t, path: String) -> (name: String, iconPath: String) {
        let ownApp = outermostApp(in: path)
        let responsible = responsiblePid(pid)
        let responsibleApp = responsible > 0 ? self.path(of: responsible).flatMap(outermostApp) : nil

        // Commands started from a terminal are not part of the terminal app.
        var bundle = responsibleApp
        if let candidate = responsibleApp,
           terminalApps.contains((candidate as NSString).lastPathComponent),
           ownApp != candidate {
            bundle = nil
        }
        if let bundle = bundle ?? ownApp {
            let file = (bundle as NSString).lastPathComponent
            let name = (file as NSString).deletingPathExtension
            // Claude Code sessions run outside the Claude desktop app; label them apart from it.
            if name == "claude" { return claudeCode }
            return (name, bundle)
        }
        let name = commandName(for: path)
        if name == "claude" { return claudeCode }
        return (name, path)
    }

    private static let claudeCode = (name: "Claude Code", iconPath: "/Applications/Claude.app")

    /// "/Applications/Cursor.app/Contents/Frameworks/Cursor Helper.app/..." -> "/Applications/Cursor.app"
    /// Chrome runs its main process from a temporary "Google Chrome.app.bundle" copy, which
    /// counts as the same app.
    private static func outermostApp(in path: String) -> String? {
        let plain = path.range(of: ".app/")
        let clone = path.range(of: ".app.bundle/")
        guard let range = [plain, clone].compactMap({ $0 }).min(by: { $0.lowerBound < $1.lowerBound })
        else { return nil }
        let app = String(path[..<range.lowerBound]) + ".app"
        guard range == clone else { return app }
        return installedApp(forClone: String(path[..<range.upperBound])) ?? app
    }

    private static var installedApps: [String: String] = [:]

    /// The clone sits in a temporary folder under a name that is not an app, so it has no
    /// app icon and cannot be opened. Its bundle identifier leads back to the installed app.
    private static func installedApp(forClone clone: String) -> String? {
        if let cached = installedApps[clone] { return cached }
        guard let identifier = Bundle(path: clone)?.bundleIdentifier,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
        else { return nil }
        installedApps[clone] = url.path
        return url.path
    }

    /// Executable name, skipping version-number folders such as ".../claude/versions/2.1.337".
    private static func commandName(for path: String) -> String {
        var parts = path.split(separator: "/").map(String.init)
        while let last = parts.last, parts.count > 1,
              last == "versions" || last.allSatisfy({ $0.isNumber || $0 == "." }) {
            parts.removeLast()
        }
        return parts.last ?? path
    }

    private static func allPids() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let found = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard found > 0 else { return [] }
        return pids.prefix(Int(found)).filter { $0 > 0 }
    }

    private static func path(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(cString: buffer) : nil
    }

    /// Physical footprint: the "Memory" column in Activity Monitor, compressed pages included.
    private static func footprint(of pid: pid_t) -> UInt64? {
        var info = rusage_info_v2()
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        return status == 0 ? info.ri_phys_footprint : nil
    }

    private static func sysctlValue<T>(_ name: String, _ initial: T) -> T {
        var value = initial
        var size = MemoryLayout<T>.size
        withUnsafeMutableBytes(of: &value) { _ = sysctlbyname(name, $0.baseAddress, &size, nil, 0) }
        return value
    }
}
