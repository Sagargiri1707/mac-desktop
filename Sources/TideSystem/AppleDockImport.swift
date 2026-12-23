import Foundation
import TideCore

/// Reads what is pinned in Apple's Dock. Never writes to it.
public enum AppleDockImport {
    public static func pinnedItems() -> [PinnedItem] {
        let domain = "com.apple.dock" as CFString
        func entries(_ key: String) -> [[String: Any]] {
            CFPreferencesCopyAppValue(key as CFString, domain) as? [[String: Any]] ?? []
        }
        return pinnedItems(apps: entries("persistent-apps"), others: entries("persistent-others"))
    }

    static func pinnedItems(apps: [[String: Any]], others: [[String: Any]]) -> [PinnedItem] {
        // Apple always shows Finder first, but does not list it.
        let finder = PinnedItem(
            .app(bundleID: "com.apple.finder", path: "/System/Library/CoreServices/Finder.app"))
        return [finder] + apps.compactMap(item) + others.compactMap(item)
    }

    private static func item(_ entry: [String: Any]) -> PinnedItem? {
        let type = entry["tile-type"] as? String ?? ""
        if type.hasSuffix("spacer-tile") { return PinnedItem(.spacer) }
        guard let data = entry["tile-data"] as? [String: Any], let file = data["file-data"] as? [String: Any],
            let text = file["_CFURLString"] as? String,
            let url = text.hasPrefix("/") ? URL(fileURLWithPath: text) : URL(string: text)
        else { return nil }
        return pinnedItem(for: url)
    }

    /// An app or folder on disk, ready to pin. Nil for other files and missing ones.
    public static func pinnedItem(for url: URL) -> PinnedItem? {
        var isFolder: ObjCBool = false
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder),
            isFolder.boolValue
        else { return nil }
        if url.pathExtension == "app" {
            guard let bundleID = Bundle(url: url)?.bundleIdentifier else { return nil }
            return PinnedItem(.app(bundleID: bundleID, path: url.path))
        }
        return PinnedItem(.folder(path: url.path))
    }
}
