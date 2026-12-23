import Foundation

public enum WidgetKind: String, Codable, CaseIterable, Sendable {
    case music, meeting, reminders, weather, stats, timer

    public var name: String {
        switch self {
        case .music: "Music"
        case .meeting: "Next Meeting"
        case .reminders: "Reminders"
        case .weather: "Weather"
        case .stats: "Mac Stats"
        case .timer: "Timer"
        }
    }

    /// Width relative to an app icon.
    public var widthUnits: Double {
        switch self {
        case .music, .meeting, .reminders: 3.4
        case .stats: 2.5
        case .weather, .timer: 2.1
        }
    }
}

public struct City: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var region: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, region: String, latitude: Double, longitude: Double) {
        self.name = name
        self.region = region
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct WidgetSettings: Codable, Equatable, Sendable {
    public static let timerChoices = [5, 10, 15, 25, 45, 60]
    public var city: City?
    public var timerMinutes = 25

    public init() {}
}

// MARK: Weather

public struct Weather: Equatable, Sendable {
    public var celsius: Double
    public var high: Double
    public var low: Double
    /// The World Meteorological Organization's weather code.
    public var code: Int
    public var isDay: Bool

    public init(celsius: Double, high: Double, low: Double, code: Int, isDay: Bool) {
        self.celsius = celsius
        self.high = high
        self.low = low
        self.code = code
        self.isDay = isDay
    }

    public init?(forecast data: Data) {
        struct Reply: Decodable {
            struct Current: Decodable {
                let celsius: Double
                let code: Int
                let isDay: Int
                enum CodingKeys: String, CodingKey {
                    case celsius = "temperature_2m"
                    case code = "weather_code"
                    case isDay = "is_day"
                }
            }
            struct Daily: Decodable {
                let highs: [Double]
                let lows: [Double]
                enum CodingKeys: String, CodingKey {
                    case highs = "temperature_2m_max"
                    case lows = "temperature_2m_min"
                }
            }
            let current: Current
            let daily: Daily
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
            let high = reply.daily.highs.first,
            let low = reply.daily.lows.first
        else { return nil }
        self.init(
            celsius: reply.current.celsius, high: high, low: low, code: reply.current.code,
            isDay: reply.current.isDay == 1)
    }

    public var summary: String {
        switch code {
        case 0: isDay ? "Sunny" : "Clear"
        case 1, 2: "Partly cloudy"
        case 3: "Cloudy"
        case 45, 48: "Fog"
        case 51...57: "Drizzle"
        case 61...67, 80...82: "Rain"
        case 71...77, 85, 86: "Snow"
        case 95...99: "Storms"
        default: ""
        }
    }

    /// An SF Symbol name.
    public var symbol: String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }
}

/// What moves in the weather widget. Clouds and fog stay still.
public enum SkyMotion: Sendable {
    case rain, snow, sun
}

extension Weather {
    public var motion: SkyMotion? {
        switch code {
        case 51...67, 80...82, 95...99: .rain
        case 71...77, 85, 86: .snow
        case 0, 1: isDay ? .sun : nil
        default: nil
        }
    }
}

public func cities(fromSearch data: Data) -> [City] {
    struct Reply: Decodable {
        struct Place: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let country: String?
            let admin1: String?
        }
        let results: [Place]?
    }
    let places = (try? JSONDecoder().decode(Reply.self, from: data))?.results ?? []
    return places.map { place in
        let region = [place.admin1, place.country].compactMap { $0 }.joined(separator: ", ")
        return City(name: place.name, region: region, latitude: place.latitude, longitude: place.longitude)
    }
}

// MARK: Timer

public struct Countdown: Equatable, Sendable {
    public private(set) var duration: Double
    private var left: Double
    private var endsAt: Double?

    public init(minutes: Int) { self.init(seconds: Double(minutes) * 60) }

    public init(seconds: Double) {
        duration = seconds
        left = seconds
    }

    public var isRunning: Bool { endsAt != nil }

    public func remaining(at now: Double) -> Double { max(endsAt.map { $0 - now } ?? left, 0) }

    public func isDone(at now: Double) -> Bool { remaining(at: now) == 0 }

    /// Starts or pauses. A finished timer goes back to its full length.
    public mutating func toggle(at now: Double) {
        if isDone(at: now) {
            left = duration
            endsAt = nil
        } else if endsAt != nil {
            left = remaining(at: now)
            endsAt = nil
        } else {
            endsAt = now + left
        }
    }

    public static func label(_ seconds: Double) -> String {
        // Rounded up, so a 5 minute timer starts at 5:00 and reaches 0:00 only when it ends.
        let whole = Int(seconds.rounded(.up))
        return "\(whole / 60):" + (whole % 60 < 10 ? "0" : "") + "\(whole % 60)"
    }
}

// MARK: Music

public struct Track: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var isPlaying: Bool
    /// The app playing it.
    public var player: String

    public init(title: String, artist: String, isPlaying: Bool, player: String) {
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
        self.player = player
    }

    /// Music and Spotify announce the same three facts. Nil when playback has stopped.
    public init?(announcement info: [String: String], player: String) {
        guard let state = info["Player State"], state != "Stopped", let title = info["Name"], !title.isEmpty
        else { return nil }
        self.init(title: title, artist: info["Artist"] ?? "", isPlaying: state == "Playing", player: player)
    }
}

// MARK: Meetings

public struct Meeting: Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var link: URL?
    /// An invitation the user has not answered.
    public var needsReply: Bool
    /// The same for every date of a repeating event.
    public var series: String

    public init(
        title: String, start: Date, end: Date, link: URL? = nil, needsReply: Bool = false, series: String = ""
    ) {
        self.title = title
        self.start = start
        self.end = end
        self.link = link
        self.needsReply = needsReply
        self.series = series
    }

    public func countdown(at now: Date) -> String {
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return "Now" }
        if minutes < 60 { return "in \(minutes) min" }
        return minutes % 60 == 0 ? "in \(minutes / 60) h" : "in \(minutes / 60) h \(minutes % 60) min"
    }
}

/// The meeting to show. One that has started stays for ten minutes, so there is time to join late.
public func nextMeeting(_ meetings: [Meeting], at now: Date) -> Meeting? {
    meetings.filter { $0.end > now && $0.start > now.addingTimeInterval(-600) }
        .min { $0.start < $1.start }
}

/// Invitations still waiting for an answer, soonest first. A repeating event counts once.
public func pendingInvites(_ meetings: [Meeting], at now: Date) -> [Meeting] {
    var seen: Set<String> = []
    return meetings.filter { $0.needsReply && $0.end > now }.sorted { $0.start < $1.start }
        .filter { $0.series.isEmpty || seen.insert($0.series).inserted }
}

/// A date the way people say it: "Today, 5:00 PM", "Tomorrow", "Friday" or "3 Jan".
public func friendlyDate(
    _ date: Date, hasTime: Bool, at now: Date, calendar: Calendar = .current, locale: Locale = .current
) -> String {
    var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    let days =
        calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
        ).day ?? 0
    let day =
        switch days {
        case -1: "Yesterday"
        case 0: "Today"
        case 1: "Tomorrow"
        case 2...6: date.formatted(style.weekday(.wide))
        default: date.formatted(style.day().month(.abbreviated))
        }
    guard hasTime else { return day }
    style = style.hour().minute()
    return day + ", " + date.formatted(style)
}

// MARK: Reminders

public struct Reminder: Equatable, Sendable {
    public var id: String
    public var title: String
    public var due: Date?
    /// False when it is due on a day, at no special time.
    public var hasTime: Bool
    /// From 1, the highest, to 9. Zero means none.
    public var priority: Int

    public init(id: String, title: String, due: Date? = nil, hasTime: Bool = false, priority: Int = 0) {
        self.id = id
        self.title = title
        self.due = due
        self.hasTime = hasTime
        self.priority = priority
    }

    public func isOverdue(at now: Date, calendar: Calendar = .current) -> Bool {
        guard let due else { return false }
        return due < (hasTime ? now : calendar.startOfDay(for: now))
    }
}

/// What is due first comes first. Those without a date follow, the most important ones leading.
public func inOrder(_ reminders: [Reminder]) -> [Reminder] {
    func rank(_ reminder: Reminder) -> (Date, Int, String) {
        (reminder.due ?? .distantFuture, reminder.priority == 0 ? 10 : reminder.priority, reminder.title)
    }
    return reminders.sorted { rank($0) < rank($1) }
}

/// The first video call link in an event's text. Only known services count, and only over HTTPS.
public func meetingLink(in texts: [String?]) -> URL? {
    let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com"]
    guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
        return nil
    }
    for text in texts.compactMap({ $0 }) {
        for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let url = match.url, url.scheme == "https", let host = url.host()?.lowercased() else {
                continue
            }
            if hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return url }
        }
    }
    return nil
}
