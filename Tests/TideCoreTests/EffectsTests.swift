import Foundation
import Testing
import TideCore

private let gigabyte: UInt64 = 1_073_741_824

private func heat(_ percents: [UInt64], limit: Double = 0.15) -> [Heat?] {
    var tracker = HeatTracker()
    return percents.map { percent in
        let app = AppMemory(pid: 1, bytes: gigabyte * percent, isApproximate: false)
        tracker.update([1: app], installed: 100 * gigabyte, limit: limit)
        return tracker.stages[1]
    }
}

@Test func heatClimbsWithMemory() {
    #expect(heat([10, 14, 15, 30]) == [nil, nil, .hot, .burning])
    #expect(heat([5, 9, 10], limit: 0.05) == [.hot, .hot, .burning])
}

@Test func heatDoesNotFlickerNearABoundary() {
    #expect(heat([15, 14, 13]) == [.hot, .hot, nil])
    #expect(heat([30, 28, 26, 1]) == [.burning, .burning, .hot, nil])
}

@Test func anAppFallsAsleepOnlyWhenLeftAlone() {
    var used = LastUsed()
    #expect(used.asleep(among: ["a", "b"], after: 100, at: 0).isEmpty)
    used.used("a", at: 60)
    #expect(used.asleep(among: ["a", "b"], after: 100, at: 100) == ["b"])
    #expect(used.asleep(among: ["a"], after: 100, at: 170) == ["a"])
    // Quitting and opening again starts fresh.
    #expect(used.asleep(among: ["a", "b"], after: 100, at: 170) == ["a"])
}

@Test func onlyNewMessagesCountAsMoreUnread() {
    #expect(isMoreUnread("1", than: nil))
    #expect(isMoreUnread("10", than: "9"))
    #expect(!isMoreUnread("2", than: "3"))
    #expect(!isMoreUnread("3", than: "3"))
    #expect(!isMoreUnread(nil, than: "3"))
    #expect(!isMoreUnread("•", than: "3"))
}

@Test(arguments: [
    // Published sunrise and sunset, checked ten minutes either side.
    ("2026-06-21T03:33:00Z", true, 51.5, -0.12), ("2026-06-21T03:53:00Z", false, 51.5, -0.12),
    ("2026-12-21T15:43:00Z", false, 51.5, -0.12), ("2026-12-21T16:03:00Z", true, 51.5, -0.12),
    ("2026-06-21T12:00:00Z", true, -33.87, 151.2), ("2026-06-21T02:00:00Z", false, -33.87, 151.2),
])
func nightFollowsTheSun(time: String, expected: Bool, latitude: Double, longitude: Double) throws {
    let date = try Date(time, strategy: .iso8601)
    #expect(isNight(at: date, latitude: latitude, longitude: longitude) == expected)
}

@Test func withoutACityNightIsSevenToSeven() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    let noon = try Date("2026-03-01T12:00:00Z", strategy: .iso8601)
    #expect(!isNight(at: noon, city: nil, calendar: calendar))
    #expect(isNight(at: noon + 7 * 3600, city: nil, calendar: calendar))
}

@Test func theAccentIsTheStrongestColourNotTheAverage() throws {
    let red = RGBA(0.6, 0.05, 0.05)
    let picture =
        Array(repeating: RGBA(0.5, 0.5, 0.5), count: 60) + Array(repeating: red, count: 40)
        + Array(repeating: RGBA(0.1, 0.1, 0.5), count: 10)
    let accent = try #require(accentColor(in: picture))
    #expect(accent.red > 0.8 && accent.green < 0.2 && accent.blue < 0.2)
    #expect(accentColor(in: Array(repeating: RGBA(0.4, 0.4, 0.4), count: 50)) == nil)
}

@Test(
    arguments: [(61, SkyMotion.rain), (75, .snow), (0, .sun), (3, nil), (95, .rain)] as [(Int, SkyMotion?)])
func weatherMovesToMatchTheSky(code: Int, motion: SkyMotion?) {
    #expect(Weather(celsius: 1, high: 1, low: 1, code: code, isDay: true).motion == motion)
}
