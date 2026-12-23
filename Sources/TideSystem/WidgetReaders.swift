import CoreServices
import EventKit
import Foundation
import IOKit.ps
import TideCore

// MARK: Mac stats

public enum MacStats {
    /// Share of memory in use, counted the way Activity Monitor does: app, wired and compressed.
    public static func memoryUsed() -> Double? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let words = Int(count)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: words) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let app =
            UInt64(info.internal_page_count)
            - min(UInt64(info.purgeable_count), UInt64(info.internal_page_count))
        let pages = app + UInt64(info.wire_count) + UInt64(info.compressor_page_count)
        return min(Double(pages * UInt64(getpagesize())) / Double(ProcessInfo.processInfo.physicalMemory), 1)
    }

    /// Nil on a Mac without a battery.
    public static func battery() -> (level: Double, isCharging: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard
                let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
                    as? [String: Any],
                details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let now = details[kIOPSCurrentCapacityKey] as? Double,
                let full = details[kIOPSMaxCapacityKey] as? Double, full > 0
            else { continue }
            return (now / full, details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}

// MARK: Weather

/// Open-Meteo needs no account. It is sent the chosen city's position and nothing else.
public enum WeatherService {
    private static let session: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.timeoutIntervalForRequest = 15
        settings.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0"]
        return URLSession(configuration: settings)
    }()

    public static func weather(in city: City) async -> Weather? {
        await get(
            "https://api.open-meteo.com/v1/forecast",
            [
                "latitude": String(city.latitude), "longitude": String(city.longitude),
                "current": "temperature_2m,weather_code,is_day",
                "daily": "temperature_2m_max,temperature_2m_min", "forecast_days": "1", "timezone": "auto",
            ]
        ).flatMap(Weather.init(forecast:))
    }

    /// Nil when the service could not be reached, which is different from finding nothing.
    public static func search(_ name: String) async -> [City]? {
        await get("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "6"])
            .map(cities(fromSearch:))
    }

    private static func get(_ address: String, _ query: [String: String]) async -> Data? {
        let items = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = URL(string: address)?.appending(queryItems: items),
            let (data, reply) = try? await session.data(from: url),
            (reply as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return data
    }
}

// MARK: Music

public enum MusicPlayer: String, CaseIterable, Sendable {
    case music = "com.apple.Music"
    case spotify = "com.spotify.client"

    public enum Command: String, Sendable {
        case playPause = "playpause"
        case next = "next track"
    }

    public enum Permission: Sendable {
        case allowed, denied, notAsked, notRunning
    }

    /// Where the app announces what it plays. Listening needs no permission.
    public var announcement: Notification.Name {
        Notification.Name(
            self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged")
    }

    /// Controlling another app needs the user's OK. Asking blocks until they answer, so stay off the main thread.
    public func permission(asking: Bool) -> Permission {
        let target = NSAppleEventDescriptor(bundleIdentifier: rawValue)
        guard let address = target.aeDesc else { return .notRunning }
        switch AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, asking) {
        case noErr: return .allowed
        case OSStatus(errAEEventNotPermitted): return .denied
        case -1744: return .notAsked
        default: return .notRunning
        }
    }

    public func send(_ command: Command) {
        _ = run("tell application id \"\(rawValue)\" to \(command.rawValue)")
    }

    public func currentTrack() -> Track? {
        let script = """
            tell application id "\(rawValue)"
                if player state is stopped then return ""
                return (name of current track) & linefeed & (artist of current track) & linefeed & ¬
                    (player state is playing)
            end tell
            """
        let lines =
            run(script)?.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) ?? []
        guard lines.count >= 3, !lines[0].isEmpty else { return nil }
        return Track(title: lines[0], artist: lines[1], isPlaying: lines[2] == "true", player: rawValue)
    }

    /// Cover art. Only Music hands it over directly.
    public func artwork() -> Data? {
        guard self == .music else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tide-art-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        let script = """
            tell application id "\(rawValue)" to set art to raw data of artwork 1 of current track
            set f to open for access POSIX file "\(file.path)" with write permission
            write art to f
            close access f
            """
        guard run(script) != nil else { return nil }
        return try? Data(contentsOf: file)
    }

    /// Nil on any error.
    private func run(_ script: String) -> String? {
        let (process, output) = (Process(), Pipe())
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
    }
}

// MARK: Meetings and reminders

public actor CalendarReader {
    public enum Permission: Sendable {
        case allowed, denied, notAsked
    }

    private var store = EKEventStore()

    public init() {}

    public nonisolated var permission: Permission { permission(for: .event) }
    public nonisolated var remindersPermission: Permission { permission(for: .reminder) }

    private nonisolated func permission(for kind: EKEntityType) -> Permission {
        switch EKEventStore.authorizationStatus(for: kind) {
        case .fullAccess: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    public func ask() async {
        _ = try? await store.requestFullAccessToEvents()
        // A store made before access was given stays empty.
        store = EKEventStore()
    }

    public func askForReminders() async {
        _ = try? await store.requestFullAccessToReminders()
        store = EKEventStore()
    }

    /// Everything not ticked off yet.
    public func reminders() async -> [Reminder] {
        guard remindersPermission == .allowed else { return [] }
        let open = store.predicateForIncompleteReminders(
            withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { reply in
            store.fetchReminders(matching: open) { found in
                reply.resume(
                    returning: (found ?? []).map { item in
                        Reminder(
                            id: item.calendarItemIdentifier, title: item.title ?? "Reminder",
                            due: item.dueDateComponents.flatMap {
                                ($0.calendar ?? .current).date(from: $0)
                            },
                            hasTime: item.dueDateComponents?.hour != nil, priority: item.priority)
                    })
            }
        }
    }

    /// Ticks a reminder off. False when it is gone or cannot be changed.
    public func complete(_ id: String) -> Bool {
        guard let item = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        item.isCompleted = true
        return (try? store.save(item, commit: true)) != nil
    }

    /// Timed events in the next two weeks that the user has not declined.
    public func meetings(from now: Date) -> [Meeting] {
        guard permission == .allowed else { return [] }
        let range = store.predicateForEvents(
            withStart: now.addingTimeInterval(-3600), end: now.addingTimeInterval(14 * 86400), calendars: nil)
        return store.events(matching: range).compactMap { event in
            let answer = event.attendees?.first(where: \.isCurrentUser)?.participantStatus
            guard !event.isAllDay, event.status != .canceled, answer != .declined else { return nil }
            return Meeting(
                title: event.title ?? "Meeting", start: event.startDate, end: event.endDate,
                link: meetingLink(in: [event.url?.absoluteString, event.location, event.notes]),
                needsReply: answer == .pending, series: event.calendarItemIdentifier)
        }
    }
}
