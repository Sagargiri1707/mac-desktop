import Foundation
import Testing
import TideCore

@testable import TideSystem

/// Each test gets its own throwaway settings domain. The real Dock is never touched.
private func withSettings(_ body: (AppleDockSettings, String) throws -> Void) throws {
    let domain = "app.tide.tests.\(UUID().uuidString)"
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(domain)
    defer {
        try? FileManager.default.removeItem(at: folder)
        for key in keys { CFPreferencesSetAppValue(key as CFString, nil, domain as CFString) }
        CFPreferencesAppSynchronize(domain as CFString)
        let file = "Library/Preferences/\(domain).plist"
        try? FileManager.default.removeItem(
            at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(file))
    }
    let file = folder.appendingPathComponent("apple-dock.plist")
    try body(AppleDockSettings(domain: domain, snapshotFile: file), domain)
}

private let keys = [
    "autohide", "autohide-delay", "autohide-time-modifier", "no-bouncing", "tilesize", "magnification",
]

private func value(_ key: String, _ domain: String) -> Double? {
    CFPreferencesAppSynchronize(domain as CFString)
    return (CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? NSNumber)?.doubleValue
}

@Test func damagedSnapshotIsNeverOverwritten() throws {
    try withSettings { settings, domain in
        try settings.hide(owner: 1)
        let damaged = Data("incomplete".utf8)
        try damaged.write(to: settings.snapshotFile)
        #expect(throws: CocoaError.self) { try settings.hide(owner: 2) }
        #expect(try Data(contentsOf: settings.snapshotFile) == damaged)
    }
}

@Test func unsetSettingsAreRemovedAgain() throws {
    try withSettings { settings, domain in
        try settings.hide(owner: 1)
        #expect(settings.isHidden)
        #expect(value("autohide-delay", domain) == 1000)
        settings.restore()
        #expect(keys.allSatisfy { value($0, domain) == nil })
        #expect(!settings.isHidden)
        settings.restore()
        #expect(keys.allSatisfy { value($0, domain) == nil })
    }
}

@Test func hidingTwiceKeepsTheTrueOriginals() throws {
    try withSettings { settings, domain in
        CFPreferencesSetAppValue("autohide-delay" as CFString, 0.4 as CFNumber, domain as CFString)
        try settings.hide(owner: 1)
        try settings.hide(owner: 2)
        settings.restore(ifOwnedBy: 1)
        #expect(settings.isHidden)
        settings.restore(ifOwnedBy: 2)
        #expect(value("autohide-delay", domain) == 0.4)
        #expect(value("autohide", domain) == nil)
    }
}

@Test func theIconSizeComesBackEvenAfterAnOlderVersionsCrash() throws {
    try withSettings { settings, domain in
        CFPreferencesSetAppValue("tilesize" as CFString, 68 as CFNumber, domain as CFString)
        try settings.hide(owner: 1)
        #expect(value("tilesize", domain) == 1)
        settings.restore()
        #expect(value("tilesize", domain) == 68)

        // Left behind by a version that knew nothing about the size.
        let old: [String: Any] = ["owner": 1, "values": ["autohide-delay": 0.4]]
        let data = try PropertyListSerialization.data(fromPropertyList: old, format: .xml, options: 0)
        try data.write(to: settings.snapshotFile)
        try settings.hide(owner: 2)
        settings.restore()
        #expect(value("tilesize", domain) == 68)
        #expect(value("autohide-delay", domain) == 0.4)
        #expect(value("autohide", domain) == nil)

        try data.write(to: settings.snapshotFile)
        settings.restore()
        #expect(value("tilesize", domain) == 68)
    }
}

@Test func theWatchdogRestoresAfterAForcedKill() throws {
    try withSettings { settings, domain in
        let tide = Process()
        tide.executableURL = URL(fileURLWithPath: "/bin/sleep")
        tide.arguments = ["60"]
        try tide.run()
        try settings.hide(owner: tide.processIdentifier)
        let helper = Bundle(for: BundleToken.self).bundleURL.deletingLastPathComponent()
            .appendingPathComponent("TideWatchdog")
        let watchdog = try Watchdog.launch(
            executable: helper, watching: tide.processIdentifier, settings: settings)
        Thread.sleep(forTimeInterval: 0.3)
        #expect(watchdog.isRunning && settings.isHidden)
        kill(tide.processIdentifier, SIGKILL)
        let deadline = Date(timeIntervalSinceNow: 5)
        while watchdog.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        #expect(!watchdog.isRunning)
        #expect(keys.allSatisfy { value($0, domain) == nil })
    }
}

private final class BundleToken {}

@Test func importKeepsOrderAndSkipsMissingFiles() {
    func entry(_ url: String) -> [String: Any] {
        ["tile-type": "file-tile", "tile-data": ["file-data": ["_CFURLString": url]]]
    }
    let items = AppleDockImport.pinnedItems(
        apps: [
            entry("file:///System/Applications/Notes.app/"), entry("file:///Applications/Gone.app/"),
            ["tile-type": "small-spacer-tile"], entry("file:///System/Applications/Mail.app/"),
        ],
        others: [entry("file:///Applications/")])
    #expect(
        items.map { $0.bundleID ?? "-" } == [
            "com.apple.finder", "com.apple.Notes", "-", "com.apple.mail", "-",
        ])
    #expect(items.last?.kind == .folder(path: "/Applications"))
}
