import AppKit

/// Hides Apple's Dock by changing its own auto-hide settings, and puts back exactly what was there.
///
/// The original settings live in a file while Apple's Dock is hidden. The file existing means "not restored
/// yet", so whoever finds it next (Tide, or its watchdog after a crash) can finish the job.
public struct AppleDockSettings: Sendable {
    public static let appleDomain = "com.apple.dock"
    /// Undocumented: a delay this long means the Dock never slides out by itself.
    private static let hidden: [(key: String, value: Double)] = [
        ("autohide", 1), ("autohide-delay", 1000), ("autohide-time-modifier", 0), ("no-bouncing", 1),
        // Mission Control shows the Dock even while it hides. This small, it fits behind Tide.
        ("tilesize", 1), ("magnification", 0),
    ]
    /// Everything recorded by versions that did not list what they saved.
    private static let firstKeys = ["autohide", "autohide-delay", "autohide-time-modifier", "no-bouncing"]
    private static let booleans: Set<String> = ["autohide", "no-bouncing", "magnification"]

    /// Read only. False when Apple's Dock has not said.
    public static var isTrashFull: Bool {
        CFPreferencesAppSynchronize(appleDomain as CFString)
        return CFPreferencesGetAppBooleanValue("trash-full" as CFString, appleDomain as CFString, nil)
    }

    let domain: String
    let snapshotFile: URL

    public init(domain: String = appleDomain, snapshotFile: URL) {
        self.domain = domain
        self.snapshotFile = snapshotFile
    }

    public var isHidden: Bool { FileManager.default.fileExists(atPath: snapshotFile.path) }

    /// - Parameter owner: the process that must stay alive. Its watchdog ignores snapshots owned by others.
    public func hide(owner: Int32) throws {
        // An existing snapshot holds the true originals; the current values are already ours.
        var originals = currentValues()
        if isHidden {
            guard let saved = readSnapshot(), let values = saved["values"] as? [String: Any] else {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: snapshotFile])
            }
            // Settings an older version did not touch are still the user's own.
            for key in Self.keys(in: saved) { originals[key] = values[key] }
        }
        let snapshot: [String: Any] = [
            "owner": Int(owner), "values": originals, "keys": Self.hidden.map(\.key),
        ]
        let data = try PropertyListSerialization.data(
            fromPropertyList: snapshot, format: .xml, options: 0)
        try FileManager.default.createDirectory(
            at: snapshotFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: snapshotFile, options: .atomic)
        for (key, value) in Self.hidden {
            set(key, Self.booleans.contains(key) ? (value == 1) as CFBoolean : value as CFNumber)
        }
        finish()
    }

    /// Does nothing when there is nothing to restore.
    public func restore() {
        guard let saved = readSnapshot(), let originals = saved["values"] as? [String: Any] else { return }
        for key in Self.keys(in: saved) {
            // Nil removes the setting, which is how a default looks.
            set(key, originals[key] as CFPropertyList?)
        }
        finish()
        try? FileManager.default.removeItem(at: snapshotFile)
    }

    public func restore(ifOwnedBy owner: Int32) {
        if readSnapshot()?["owner"] as? Int == Int(owner) { restore() }
    }

    private static func keys(in snapshot: [String: Any]) -> [String] {
        snapshot["keys"] as? [String] ?? firstKeys
    }

    private func currentValues() -> [String: Any] {
        CFPreferencesAppSynchronize(domain as CFString)
        var values: [String: Any] = [:]
        for (key, _) in Self.hidden {
            values[key] = CFPreferencesCopyAppValue(key as CFString, domain as CFString)
        }
        return values
    }

    private func readSnapshot() -> [String: Any]? {
        guard let data = try? Data(contentsOf: snapshotFile) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    private func set(_ key: String, _ value: CFPropertyList?) {
        CFPreferencesSetAppValue(key as CFString, value, domain as CFString)
    }

    private func finish() {
        CFPreferencesAppSynchronize(domain as CFString)
        // The Dock reads these only when it starts. macOS reopens it at once.
        guard domain == Self.appleDomain else { return }
        for dock in NSRunningApplication.runningApplications(withBundleIdentifier: domain) {
            dock.forceTerminate()
        }
    }
}
