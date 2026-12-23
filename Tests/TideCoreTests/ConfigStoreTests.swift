import Foundation
import Testing

@testable import TideCore

private func withFolder(_ body: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(folder)
}

@Test func savedConfigComesBackTheSame() throws {
    try withFolder { folder in
        var config = Config(items: [PinnedItem(.app(bundleID: "a", path: "/a")), PinnedItem(.spacer)])
        config.styles["a"] = IconStyle()
        config.styles["a"]?.material = .gold
        config.settings.overrides["a"] = AppOverride()
        config.applyTidy([])
        let store = ConfigStore(folder: folder)
        try store.save(config)
        #expect(store.load() == config)
    }
}

@Test func aDamagedFileIsKeptAsABackup() throws {
    try withFolder { folder in
        try Data("{oops".utf8).write(to: folder.appendingPathComponent("config.json"))
        #expect(ConfigStore(folder: folder).load() == nil)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.count == 1 && names[0].hasPrefix("config-damaged-"))
    }
}

@Test func settingsMissingFromAnOlderFileUseDefaults() throws {
    try withFolder { folder in
        let store = ConfigStore(folder: folder)
        var config = Config()
        config.settings.iconSize = 70
        try store.save(config)
        let file = folder.appendingPathComponent("config.json")
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var settings = try #require(json["settings"] as? [String: Any])
        settings["heavyLimit"] = nil
        settings["livingIcons"] = nil
        settings["stillIcons"] = nil
        json["settings"] = settings
        json["theme"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        #expect(store.load() == config)
    }
}
