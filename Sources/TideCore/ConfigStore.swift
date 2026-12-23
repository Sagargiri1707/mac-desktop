import Foundation

/// Loads and saves the config file.
public struct ConfigStore: Sendable {
    public let folder: URL
    private var file: URL { folder.appendingPathComponent("config.json") }

    public init(folder: URL) {
        self.folder = folder
    }

    /// Nil when there is nothing usable. A damaged file is kept beside the new one, never deleted.
    public func load() -> Config? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        if let config = decode(data), config.isUsable { return config }
        let stamp = Int(Date().timeIntervalSince1970)
        let backup = folder.appendingPathComponent("config-damaged-\(stamp).json")
        try? FileManager.default.moveItem(at: file, to: backup)
        return nil
    }

    public func save(_ config: Config) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: file, options: .atomic)
    }

    /// Settings added in a later version are missing from older files, so defaults fill the gaps.
    private func decode(_ data: Data) -> Config? {
        guard var saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            saved["layouts"] != nil
        else { return nil }
        // Before vibes there was only a switch for snow.
        if var settings = saved["settings"] as? [String: Any], settings["snowsInDecember"] as? Bool == false,
            settings["vibe"] == nil
        {
            settings["vibe"] = Vibe.off.rawValue
            saved["settings"] = settings
        }
        guard
            let defaults = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Config()))
                as? [String: Any],
            let merged = try? JSONSerialization.data(withJSONObject: Self.fill(saved, from: defaults))
        else { return nil }
        return try? JSONDecoder().decode(Config.self, from: merged)
    }

    private static func fill(_ saved: [String: Any], from defaults: [String: Any]) -> [String: Any] {
        defaults.merging(saved) { fallback, value in
            guard let fallback = fallback as? [String: Any], let value = value as? [String: Any] else {
                return value
            }
            return fill(value, from: fallback)
        }
    }
}
