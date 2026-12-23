import Foundation
import Testing

@testable import TideCore

@Test func forecastAndCitySearchAreRead() throws {
    let forecast = """
        {"current":{"temperature_2m":9.3,"weather_code":1,"is_day":1},
         "daily":{"temperature_2m_max":[11.9],"temperature_2m_min":[6.2]}}
        """
    let weather = try #require(Weather(forecast: Data(forecast.utf8)))
    #expect(weather == Weather(celsius: 9.3, high: 11.9, low: 6.2, code: 1, isDay: true))
    #expect(weather.symbol == "cloud.sun.fill")
    #expect(Weather(forecast: Data("{\"error\":true}".utf8)) == nil)

    let search = """
        {"results":[{"name":"London","latitude":51.5,"longitude":-0.1,"country":"United Kingdom",
        "admin1":"England"},{"name":"Nowhere","latitude":1,"longitude":2}]}
        """
    let found = cities(fromSearch: Data(search.utf8))
    #expect(found.map(\.region) == ["England, United Kingdom", ""])
    #expect(cities(fromSearch: Data("{}".utf8)).isEmpty)
}

@Test func timerStartsPausesFinishesAndResets() {
    var timer = Countdown(minutes: 5)
    #expect(Countdown.label(timer.remaining(at: 0)) == "5:00")
    timer.toggle(at: 100)
    #expect(timer.isRunning && timer.remaining(at: 160) == 240)
    timer.toggle(at: 160)
    #expect(!timer.isRunning && timer.remaining(at: 9999) == 240)
    timer.toggle(at: 200)
    #expect(timer.isDone(at: 440) && Countdown.label(timer.remaining(at: 500)) == "0:00")
    timer.toggle(at: 500)
    #expect(!timer.isRunning && timer.remaining(at: 500) == 300)
    #expect(Countdown.label(64.2) == "1:05")
}

@Test func trackComesFromThePlayersAnnouncement() {
    let info = ["Player State": "Playing", "Name": "Song", "Artist": "Band"]
    #expect(
        Track(announcement: info, player: "p")
            == Track(title: "Song", artist: "Band", isPlaying: true, player: "p"))
    #expect(Track(announcement: ["Player State": "Stopped", "Name": "Song"], player: "p") == nil)
    #expect(Track(announcement: [:], player: "p") == nil)
}

@Test func nextMeetingKeepsOneThatJustStarted() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func meeting(_ title: String, _ start: Double, _ end: Double) -> Meeting {
        Meeting(title: title, start: now + start * 60, end: now + end * 60)
    }
    let meetings = [meeting("later", 90, 120), meeting("just began", -5, 25), meeting("long ago", -40, 60)]
    #expect(nextMeeting(meetings, at: now)?.title == "just began")
    #expect(nextMeeting(meetings, at: now + 360)?.title == "later")
    #expect(nextMeeting([meeting("over", -5, -1)], at: now) == nil)
    #expect(meeting("a", 12, 20).countdown(at: now) == "in 12 min")
    #expect(meeting("a", 90, 120).countdown(at: now) == "in 1 h 30 min")
    #expect(meeting("a", -2, 20).countdown(at: now) == "Now")
}

@Test func onlyRealCallLinksCount() {
    let zoom = "Join: https://acme.zoom.us/j/123?pwd=x thanks"
    #expect(meetingLink(in: [nil, "Room 4", zoom])?.absoluteString == "https://acme.zoom.us/j/123?pwd=x")
    #expect(meetingLink(in: ["https://meet.google.com/abc-defg-hij"]) != nil)
    #expect(
        meetingLink(in: ["https://evilzoom.us/j/1", "https://zoom.us.evil.com/j", "http://zoom.us/j/1"])
            == nil)
}

@Test func widgetsAreSavedPinnedAndSurviveTidy() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let widget = PinnedItem(.widget(kind: .weather))
    var config = Config(items: [widget, PinnedItem(.app(bundleID: "a", path: "/a"))])
    config.widgets.city = City(name: "Pune", region: "India", latitude: 18.5, longitude: 73.9)
    let store = ConfigStore(folder: folder)
    try store.save(config)
    #expect(store.load() == config)
    let tidy = tidied(config.activeLayout.items) { _, _ in .work }
    #expect(tidy.last == widget)
    #expect(makeTiles(pinned: [widget], running: []).first?.kind == .widget(.weather))
}

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}

@Test func onlyUnansweredInvitesCountAndASeriesCountsOnce() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func invite(_ title: String, _ hours: Double, series: String, needsReply: Bool = true) -> Meeting {
        Meeting(
            title: title, start: now + hours * 3600, end: now + hours * 3600 + 1800, needsReply: needsReply,
            series: series)
    }
    let found = pendingInvites(
        [
            invite("weekly 2", 200, series: "w"), invite("weekly 1", 30, series: "w"),
            invite("soon", 2, series: "s"), invite("accepted", 1, series: "a", needsReply: false),
            invite("over", -5, series: "o"),
        ], at: now)
    #expect(found.map(\.title) == ["soon", "weekly 1"])
}

@Test func remindersAreOrderedByDateThenImportance() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let list = [
        Reminder(id: "1", title: "someday"), Reminder(id: "2", title: "important", priority: 1),
        Reminder(id: "3", title: "later", due: now + 9000), Reminder(id: "4", title: "late", due: now - 9000),
    ]
    #expect(inOrder(list).map(\.title) == ["late", "later", "important", "someday"])
}

@Test func aReminderForTodayIsNotOverdueUntilTomorrow() {
    // 12 January 1970, 13:46 GMT.
    let now = Date(timeIntervalSince1970: 1_000_000)
    let midnight = utc.startOfDay(for: now)
    #expect(!Reminder(id: "a", title: "a", due: midnight).isOverdue(at: now, calendar: utc))
    #expect(Reminder(id: "a", title: "a", due: midnight - 1).isOverdue(at: now, calendar: utc))
    #expect(Reminder(id: "a", title: "a", due: now - 60, hasTime: true).isOverdue(at: now, calendar: utc))
    #expect(!Reminder(id: "a", title: "a").isOverdue(at: now, calendar: utc))
}

@Test func datesReadTheWayPeopleSayThem() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func say(_ days: Double, hasTime: Bool = false) -> String {
        friendlyDate(
            now + days * 86400, hasTime: hasTime, at: now, calendar: utc, locale: Locale(identifier: "en_GB"))
    }
    #expect([say(-1), say(0), say(1), say(3)] == ["Yesterday", "Today", "Tomorrow", "Thursday"])
    #expect(say(20) == "1 Feb")
    #expect(say(0, hasTime: true) == "Today, 13:46")
}
