import Foundation
import Testing

@testable import TideCore

private func day(_ month: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: month, day: 10, hour: 12))!
}

@Test func theAutomaticVibeFollowsTheSeasonsOnBothHalvesOfTheEarth() {
    #expect(
        [1, 4, 7, 10, 12].map { Vibe.auto.drawn(on: day($0)) } == [.snow, .spring, .summer, .autumn, .snow])
    #expect(
        [1, 4, 7, 10].map { Vibe.auto.drawn(on: day($0), latitude: -33) } == [
            .summer, .autumn, .snow, .spring,
        ])
    #expect(Vibe.beach.drawn(on: day(12)) == .beach)
    #expect(Vibe.off.drawn(on: day(12)) == nil)
}

@Test func someoneWhoTurnedSnowOffKeepsAPlainDock() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = ConfigStore(folder: folder)
    try store.save(Config())
    let file = folder.appendingPathComponent("config.json")
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    var settings = try #require(json["settings"] as? [String: Any])
    settings["vibe"] = nil
    settings["snowsInDecember"] = false
    json["settings"] = settings
    try JSONSerialization.data(withJSONObject: json).write(to: file)
    #expect(store.load()?.settings.vibe == .off)
}
