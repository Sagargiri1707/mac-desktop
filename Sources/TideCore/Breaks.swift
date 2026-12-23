import Foundation

/// A nudge that comes back at a steady pace, like "Drink water" every 15 minutes.
public struct BreakReminder: Codable, Equatable, Identifiable, Sendable {
    public static let minuteChoices = [5, 10, 15, 20, 25, 30, 45, 60, 90, 120]

    public var id: UUID
    public var name: String
    public var emoji: String
    public var minutes: Int
    public var isOn: Bool

    public init(id: UUID = UUID(), name: String, emoji: String, minutes: Int, isOn: Bool = false) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.minutes = minutes
        self.isOn = isOn
    }

    /// Off until the user turns them on.
    public static let presets = [
        BreakReminder(name: "Drink water", emoji: "💧", minutes: 15),
        BreakReminder(name: "Stand up", emoji: "🧍", minutes: 30),
        BreakReminder(name: "Rest your eyes", emoji: "👀", minutes: 20),
        BreakReminder(name: "Stretch", emoji: "🤸", minutes: 60),
    ]
}

/// Decides when breaks are due. Time away from the Mac counts as a break, so it starts them all over.
public struct BreakClock: Sendable {
    public static let away = 300.0
    public static let snooze = 300.0

    private var due: [UUID: (time: Double, minutes: Int)] = [:]
    private var lastTick: Double?

    public init() {}

    /// - Parameter idle: seconds since the mouse or keyboard was last used.
    /// - Returns: the breaks to show now. Ones due within the next minute come along, to interrupt only once.
    public mutating func tick(_ breaks: [BreakReminder], now: Double, idle: Double) -> [BreakReminder] {
        let slept = lastTick.map { now - $0 > Self.away } ?? false
        lastTick = now
        if slept || idle >= Self.away { due = [:] }
        let active = breaks.filter(\.isOn)
        due = due.filter { id, _ in active.contains { $0.id == id } }
        for item in active where due[item.id]?.minutes != item.minutes { restart(item, now) }
        func isDue(_ item: BreakReminder, within seconds: Double) -> Bool {
            due[item.id].map { $0.time <= now + seconds } ?? false
        }
        guard active.contains(where: { isDue($0, within: 0) }) else { return [] }
        let found = active.filter { isDue($0, within: 60) }
        for item in found { restart(item, now) }
        return found
    }

    public mutating func snooze(_ breaks: [BreakReminder], now: Double) {
        for item in breaks { due[item.id] = (now + Self.snooze, item.minutes) }
    }

    private mutating func restart(_ item: BreakReminder, _ now: Double) {
        due[item.id] = (now + Double(item.minutes) * 60, item.minutes)
    }
}
