import AppKit
import EventKit
import Observation
import TideCore
import TideSystem

/// Keeps the widgets' facts fresh, and only for widgets that are in the Dock.
@Observable
final class WidgetCenter {
    private(set) var track: Track?
    private(set) var artwork: NSImage? {
        didSet { accent = artwork.flatMap(Self.accent) }
    }
    /// The album cover's strongest colour.
    private(set) var accent: RGBA?
    private(set) var meeting: Meeting?
    /// Invitations waiting for an answer.
    private(set) var invites: [Meeting] = []
    private(set) var reminders: [Reminder] = []
    /// Just ticked off. It is saved a moment later, so a slip can be undone.
    private(set) var ticked: Reminder?
    private(set) var remindersPermission = CalendarReader.Permission.notAsked
    private(set) var calendarPermission = CalendarReader.Permission.notAsked
    private(set) var musicPermission = MusicPlayer.Permission.notRunning
    private(set) var weather: Weather?
    private(set) var memory: Double?
    private(set) var battery: (level: Double, isCharging: Bool)?
    private(set) var timer = Countdown(minutes: 25)

    @ObservationIgnored var onChange: (WidgetKind) -> Void = { _ in }
    @ObservationIgnored private var shown: Set<WidgetKind> = []
    @ObservationIgnored private var settings = WidgetSettings()
    @ObservationIgnored private let calendar = CalendarReader()
    @ObservationIgnored private var ticking: Task<Void, Never>?
    @ObservationIgnored private var loops: [WidgetKind: Task<Void, Never>] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    static var now: Double { ProcessInfo.processInfo.systemUptime }
    /// Keeps counting while the Mac sleeps, so a timer ends when it should.
    static var clock: Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }

    init() {
        calendarPermission = calendar.permission
        remindersPermission = calendar.remindersPermission
        let system = DistributedNotificationCenter.default()
        for player in MusicPlayer.allCases {
            observers.append(
                system.addObserver(forName: player.announcement, object: nil, queue: .main) {
                    [weak self] note in
                    let info = (note.userInfo ?? [:]).reduce(into: [String: String]()) { result, pair in
                        if let key = pair.key as? String, let value = pair.value as? String {
                            result[key] = value
                        }
                    }
                    MainActor.assumeIsolated {
                        self?.heard(Track(announcement: info, player: player.rawValue), from: player)
                    }
                })
        }
        observers.append(
            NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated {
                    self?.restart(.meeting)
                    self?.restart(.reminders)
                }
            })
        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.restart(.meeting)
                    self?.restart(.reminders)
                    self?.restart(.weather)
                }
            })
    }

    /// Called whenever the layout or settings change.
    func show(_ kinds: Set<WidgetKind>, settings new: WidgetSettings) {
        let old = settings
        settings = new
        if new.timerMinutes != old.timerMinutes || (loops.isEmpty && shown.isEmpty) {
            timer = Countdown(minutes: new.timerMinutes)
            stop(.timer)
            onChange(.timer)
        }
        if new.city != old.city { weather = nil }
        let added = kinds.subtracting(shown)
        for kind in shown.subtracting(kinds) where kind != .timer { stop(kind) }
        shown = kinds
        for kind in added { restart(kind) }
        if new.city != old.city && !added.contains(.weather) { restart(.weather) }
    }

    private func stop(_ kind: WidgetKind) {
        loops[kind]?.cancel()
        loops[kind] = nil
    }

    private func restart(_ kind: WidgetKind) {
        stop(kind)
        guard shown.contains(kind) else { return }
        switch kind {
        case .meeting: loops[kind] = Task { [weak self] in await self?.followCalendar() }
        case .reminders: loops[kind] = Task { [weak self] in await self?.followReminders() }
        case .weather: loops[kind] = Task { [weak self] in await self?.followWeather() }
        case .music: loops[kind] = Task { [weak self] in await self?.refreshMusic(asking: false) }
        case .stats: refreshStats()
        // One that has already rung must not ring again when its layout comes back.
        case .timer: if timer.isRunning && !timer.isDone(at: Self.clock) { followTimer() }
        }
    }

    // MARK: Stats

    /// Runs with the Dock's own readings, so it adds no timer of its own.
    func refreshStats() {
        guard shown.contains(.stats) else { return }
        memory = MacStats.memoryUsed()
        battery = MacStats.battery()
        onChange(.stats)
    }

    // MARK: Timer

    func toggleTimer() {
        timer.toggle(at: Self.clock)
        stop(.timer)
        onChange(.timer)
        if timer.isRunning { followTimer() }
    }

    func resetTimer() {
        timer = Countdown(minutes: settings.timerMinutes)
        stop(.timer)
        onChange(.timer)
    }

    private func followTimer() {
        loops[.timer] = Task { [weak self] in
            while let self, timer.isRunning, !Task.isCancelled {
                let left = timer.remaining(at: Self.clock)
                onChange(.timer)
                guard left > 0 else {
                    NSSound(named: "Glass")?.play()
                    return
                }
                // Wake just after the shown second changes.
                let step = left - (left.rounded(.up) - 1)
                try? await Task.sleep(for: .seconds(step + 0.005))
            }
        }
    }

    // MARK: Weather

    private func followWeather() async {
        while !Task.isCancelled {
            guard let city = settings.city else { return onChange(.weather) }
            let new = await WeatherService.weather(in: city)
            guard !Task.isCancelled else { return }
            // Keep the last forecast through a short loss of connection.
            if let new { weather = new }
            onChange(.weather)
            try? await Task.sleep(for: .seconds(new == nil ? 300 : 1800))
        }
    }

    // MARK: Meetings

    private func followCalendar() async {
        while !Task.isCancelled {
            calendarPermission = calendar.permission
            let meetings = await calendar.meetings(from: Date())
            guard !Task.isCancelled else { return }
            let now = Date()
            // The widget looks a day ahead for meetings, and further for invitations.
            meeting = nextMeeting(meetings.filter { $0.start < now + 86400 }, at: now)
            invites = pendingInvites(meetings, at: now)
            onChange(.meeting)
            guard calendarPermission == .allowed else { return }
            // On the minute, when the countdown changes.
            let second = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
            try? await Task.sleep(for: .seconds(60.05 - second))
        }
    }

    func askForCalendar() async {
        if calendar.permission == .notAsked { await calendar.ask() }
        calendarPermission = calendar.permission
        if calendarPermission == .denied { Self.openPrivacySettings("Calendars") }
        restart(.meeting)
    }

    // MARK: Reminders

    /// Reads again every minute, so "Overdue" appears on time.
    private func followReminders() async {
        while !Task.isCancelled {
            remindersPermission = calendar.remindersPermission
            let found = await calendar.reminders()
            guard !Task.isCancelled else { return }
            reminders = inOrder(found)
            onChange(.reminders)
            guard remindersPermission == .allowed else { return }
            let second = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
            try? await Task.sleep(for: .seconds(60.05 - second))
        }
    }

    func askForReminders() async {
        if calendar.remindersPermission == .notAsked { await calendar.askForReminders() }
        remindersPermission = calendar.remindersPermission
        if remindersPermission == .denied { Self.openPrivacySettings("Reminders") }
        restart(.reminders)
    }

    /// Ticks a reminder off after a pause in which it can be undone.
    func tick(_ reminder: Reminder) {
        let previous = ticked
        ticking?.cancel()
        ticked = reminder
        onChange(.reminders)
        ticking = Task { [weak self] in
            // Ticking a second one settles the first.
            if let previous, previous.id != reminder.id { await self?.finish(previous) }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, let self else { return }
            ticked = nil
            await finish(reminder)
        }
    }

    func undoTick() {
        ticking?.cancel()
        ticked = nil
        onChange(.reminders)
    }

    private func finish(_ reminder: Reminder) async {
        if await calendar.complete(reminder.id) {
            reminders.removeAll { $0.id == reminder.id }
        } else {
            NSSound.beep()
        }
        onChange(.reminders)
    }

    static func openPrivacySettings(_ pane: String) {
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    // MARK: Music

    private static func accent(of cover: NSImage) -> RGBA? {
        let side = 24
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        bytes.withUnsafeMutableBytes { buffer in
            guard let image = cover.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
            CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return accentColor(
            in: stride(from: 0, to: bytes.count, by: 4).map {
                RGBA(
                    Double(bytes[$0]) / 255, Double(bytes[$0 + 1]) / 255, Double(bytes[$0 + 2]) / 255,
                    Double(bytes[$0 + 3]) / 255)
            })
    }

    private var player: MusicPlayer? {
        if let track { return MusicPlayer(rawValue: track.player) }
        return MusicPlayer.allCases.first {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0.rawValue).isEmpty
        }
    }

    private func heard(_ new: Track?, from source: MusicPlayer) {
        // One player stopping must not clear what the other is playing.
        if new == nil, let track, track.player != source.rawValue { return }
        let isNewSong = new?.title != track?.title || new?.artist != track?.artist
        track = new
        if isNewSong { artwork = nil }
        onChange(.music)
        if isNewSong && shown.contains(.music) { restart(.music) }
    }

    /// Reads the current song and cover. Without `asking`, macOS never shows a prompt.
    private func refreshMusic(asking: Bool) async {
        guard let player else { return onChange(.music) }
        let (permission, song, cover) = await Task.detached {
            let permission = player.permission(asking: asking)
            guard permission == .allowed else { return (permission, Track?.none, Data?.none) }
            return (permission, player.currentTrack(), player.artwork())
        }.value
        guard !Task.isCancelled else { return }
        musicPermission = permission
        if permission == .allowed {
            track = song
            artwork = cover.flatMap(NSImage.init(data:))
        }
        onChange(.music)
    }

    func askForMusic() async {
        await refreshMusic(asking: true)
        if musicPermission == .denied { Self.openPrivacySettings("Automation") }
    }

    func control(_ command: MusicPlayer.Command) {
        guard let player else {
            AppControl.open(path: "/System/Applications/Music.app")
            return
        }
        Task {
            // Macs ask here, the first time a button is used.
            let permission = await Task.detached { player.permission(asking: true) }.value
            musicPermission = permission
            guard permission == .allowed else {
                if permission == .denied { Self.openPrivacySettings("Automation") }
                return
            }
            await Task.detached { player.send(command) }.value
            await refreshMusic(asking: false)
        }
    }

    // MARK: Clicks

    /// - Parameter part: where along the widget, from 0 to 1.
    func click(_ kind: WidgetKind, at part: Double) {
        switch kind {
        case .music:
            if part > 0.86 {
                control(.next)
            } else if part > 0.7 {
                control(.playPause)
            } else {
                openApp(player?.rawValue ?? "com.apple.Music")
            }
        case .meeting:
            if calendarPermission != .allowed {
                Task { await askForCalendar() }
            } else if part > 0.7, let link = meeting?.link {
                NSWorkspace.shared.open(link)
            } else {
                openApp("com.apple.iCal")
            }
        case .reminders:
            if remindersPermission != .allowed {
                Task { await askForReminders() }
            } else if ticked != nil {
                undoTick()
            } else if part < 0.17, let first = reminders.first {
                tick(first)
            } else {
                openApp("com.apple.reminders")
            }
        case .weather: openApp("com.apple.weather")
        case .stats: openApp("com.apple.ActivityMonitor")
        case .timer: toggleTimer()
        }
    }

    private func openApp(_ bundleID: String) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            AppControl.open(path: url.path)
        }
    }

    #if DEBUG
        /// Example facts for checking the drawing, without touching the user's calendar or music.
        func pretend(_ kind: WidgetKind, code: Int = 61) {
            switch kind {
            case .music:
                track = Track(
                    title: "A Rather Long Song Title", artist: "Some Band", isPlaying: true,
                    player: "com.apple.finder")
                artwork = NSWorkspace.shared.icon(forFile: "/System/Applications/Photos.app")
            case .meeting:
                calendarPermission = .allowed
                meeting = Meeting(
                    title: "Design review", start: Date() + 700, end: Date() + 2500,
                    link: URL(string: "https://meet.google.com/abc"))
                invites = (0..<max(code, 0) % 60).map {
                    Meeting(
                        title: "Quarterly planning \($0)", start: Date() + 90000, end: Date() + 93600,
                        needsReply: true)
                }
                if code >= 60 { meeting = nil }
            case .reminders:
                remindersPermission = .allowed
                reminders = inOrder([
                    Reminder(id: "a", title: "Send the invoice", due: Date() - 7200, hasTime: true),
                    Reminder(id: "b", title: "Call the bank", due: Date() + 90000),
                    Reminder(id: "c", title: "Buy milk"),
                ])
            case .weather:
                weather = Weather(celsius: 4, high: 6, low: 1, code: code, isDay: true)
            case .timer:
                timer = Countdown(seconds: 3)
                toggleTimer()
            default: break
            }
            onChange(kind)
        }
    #endif
}
