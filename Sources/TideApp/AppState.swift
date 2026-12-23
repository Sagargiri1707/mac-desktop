import AppKit
import IOKit.ps
import Observation
import TideCore
import TideSystem

/// The latest measurements for the apps in the Dock.
struct Readings: Equatable {
    var memory: [Int32: MemoryDisplay] = [:]
    /// Exact use for every readable app, for menus.
    var amounts: [Int32: String] = [:]
    var badges: [Int32: String] = [:]
    var busy: Set<Int32> = []
    var heat: [Int32: Heat] = [:]
    var asleep: Set<Int32> = []
    var isSavingPower = false
    /// Whole-Mac CPU use, oldest first.
    var cpuHistory: [Double] = []
}

/// The app's single source of truth. Views read it and call its methods; only it saves.
@Observable
final class AppState {
    private(set) var config: Config
    private(set) var running: [RunningApp] = []
    private(set) var readings = Readings()
    private(set) var takenShortcuts: Set<Int> = []
    var needsThemeChoice: Bool { !config.hasChosenTheme }

    /// The user is arranging the Dock in Settings, so its gaps are outlined.
    @ObservationIgnored var isArranging = false {
        didSet { if isArranging != oldValue { onDockChange() } }
    }

    /// Tiles, styles or settings changed.
    @ObservationIgnored var onDockChange: () -> Void = {}
    @ObservationIgnored var onReadings: () -> Void = {}
    @ObservationIgnored var onLaunch: (_ bundleID: String) -> Void = { _ in }
    /// A heavy app quit, giving back this much memory.
    @ObservationIgnored var onRelief: (_ bundleID: String, _ amount: String) -> Void = { _, _ in }
    @ObservationIgnored var onUnread: (_ bundleID: String) -> Void = { _ in }
    private(set) var isNight = false
    @ObservationIgnored let icons: IconCache
    let widgets = WidgetCenter()
    /// True while the Dock is out of sight, so nothing is measured for nobody.
    @ObservationIgnored var isDockHidden = false {
        didSet { if oldValue && !isDockHidden { restartReadings() } }
    }

    private let store: ConfigStore
    private let storage: IconStorage
    private let appleDock: AppleDockSettings
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var measuring: Task<Void, Never>?
    @ObservationIgnored private var shortcuts: GlobalShortcuts?
    @ObservationIgnored private var heat = HeatTracker()
    @ObservationIgnored private var day = 0
    @ObservationIgnored private var lastUsed = LastUsed()
    @ObservationIgnored private var frontID: String?
    /// Apps whose badge has been read before, so old messages do not count as new ones.
    @ObservationIgnored private var badgesKnown: Set<Int32> = []
    @ObservationIgnored private var cpu = CPUUsage()
    @ObservationIgnored private var systemCPU = SystemCPU()
    @ObservationIgnored private let processes = ProcessReader()
    @ObservationIgnored private let badges = BadgeReader()

    init(folder: URL) {
        store = ConfigStore(folder: folder)
        storage = IconStorage(folder: folder.appendingPathComponent("Icons"))
        icons = IconCache(renderer: IconRenderer(storage: storage))
        appleDock = AppleDockSettings(snapshotFile: folder.appendingPathComponent("apple-dock.plist"))
        config = store.load() ?? Config(items: AppleDockImport.pinnedItems())
    }

    var tiles: [Tile] {
        makeTiles(
            pinned: config.activeLayout.items, running: running, splitsBoxes: settings.splitsBoxes)
    }
    var theme: Theme { .named(isNight ? config.nightTheme ?? config.theme : config.theme) }
    var vibe: Vibe? { settings.vibe.drawn(on: today, latitude: config.widgets.city?.latitude) }
    #if DEBUG
        @ObservationIgnored var pretendDate: Date?
        @ObservationIgnored var pretendAsleep: Set<String> = []
        @ObservationIgnored var pretendHeat: [String: Heat] = [:]
        var today: Date { pretendDate ?? Date() }
    #else
        var today: Date { Date() }
    #endif
    var settings: DockSettings { config.settings }

    func start() {
        shortcuts = GlobalShortcuts { [weak self] digit in
            guard let self, let layout = config.layouts.first(where: { $0.shortcutDigit == digit }) else {
                return
            }
            change { $0.activate(layout.id) }
        }
        registerShortcuts()
        applyAppleDock()
        watchRunningApps()
        updateWidgets()
        restartReadings()
        save()
        updateNight()
        Task { [weak self] in
            while let self {
                try? await Task.sleep(for: .seconds(60))
                updateNight()
            }
        }
    }

    func stop() {
        saving?.cancel()
        try? store.save(config)
        if appleDock.isHidden { appleDock.restore() }
    }

    /// Checked every minute, which also turns the seasons.
    func updateNight() {
        let now = TideCore.isNight(at: today, city: config.widgets.city)
        guard now != isNight || day != Calendar.current.component(.day, from: today) else { return }
        isNight = now
        day = Calendar.current.component(.day, from: today)
        onDockChange()
    }

    // MARK: Changing things

    /// Picks the theme for the part of the day it is now.
    func pickTheme(_ id: ThemeID) {
        change {
            if isNight && $0.nightTheme != nil { $0.nightTheme = id } else { $0.theme = id }
            $0.hasChosenTheme = true
        }
    }

    func change(_ edit: (inout Config) -> Void) {
        let old = config
        edit(&config)
        guard config != old else { return }
        if config.settings.replaceAppleDock != old.settings.replaceAppleDock { applyAppleDock() }
        if config.layouts != old.layouts { registerShortcuts() }
        if config.settings != old.settings { restartReadings() }
        save()
        updateWidgets()
        isNight = TideCore.isNight(at: today, city: config.widgets.city)
        onDockChange()
    }

    private func updateWidgets() {
        let kinds = config.activeLayout.items.compactMap { item -> WidgetKind? in
            if case .widget(let kind) = item.kind { return kind }
            return nil
        }
        widgets.show(Set(kinds), settings: config.widgets)
    }

    func setStyle(_ bundleID: String, _ edit: (inout IconStyle) -> Void) {
        var style = config.styles[bundleID] ?? IconStyle()
        edit(&style)
        change { $0.styles[bundleID] = style == IconStyle() ? nil : style }
    }

    func setImage(_ url: URL, for bundleID: String) throws {
        let name = try storage.add(url)
        setStyle(bundleID) {
            $0.imageFile = name
            $0.keepsOriginal = false
        }
        removeUnusedImages()
    }

    func restoreIcons(_ bundleIDs: [String]) {
        change { config in
            for bundleID in bundleIDs { config.styles[bundleID] = nil }
        }
        removeUnusedImages()
    }

    private func removeUnusedImages() {
        storage.removeAll(except: Set(config.styles.values.compactMap(\.imageFile)))
    }

    func style(for bundleID: String) -> IconStyle {
        .resolved(custom: config.styles[bundleID], dockArt: config.art, themeMaterial: theme.material)
    }

    private func registerShortcuts() {
        takenShortcuts = shortcuts?.register(Set(config.layouts.compactMap(\.shortcutDigit))) ?? []
    }

    private func save() {
        saving?.cancel()
        saving = Task { [store] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            try? store.save(config)
        }
    }

    // MARK: Apple's Dock

    private func applyAppleDock() {
        guard settings.replaceAppleDock else { return appleDock.restore() }
        let me = getpid()
        do {
            try appleDock.hide(owner: me)
            let helper = Bundle.main.executableURL!.deletingLastPathComponent()
                .appendingPathComponent("TideWatchdog")
            try Watchdog.launch(executable: helper, watching: me, settings: appleDock)
        } catch {
            // Without a watchdog a crash could leave the Mac with no Dock, so put it back.
            appleDock.restore()
            config.settings.replaceAppleDock = false
            NSAlert(error: error).runModal()
        }
    }

    // MARK: Running apps

    private func watchRunningApps() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            // Some apps only join the Dock some time after they launch.
            NSWorkspace.didActivateApplicationNotification,
        ] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRunningApps() }
            }
        }
        center.addObserver(
            forName: NSWorkspace.willLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let bundleID = app?.bundleIdentifier, app?.activationPolicy == .regular else { return }
            MainActor.assumeIsolated { self?.onLaunch(bundleID) }
        }
        refreshRunningApps()
    }

    private func noteUse() {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        for id in [frontID, front].compactMap({ $0 }) { lastUsed.used(id, at: WidgetCenter.now) }
        frontID = front
    }

    /// Finder never sleeps, and neither does whatever is playing the music.
    private func sleepers(_ apps: [Int32: String]) -> Set<Int32> {
        noteUse()
        guard settings.sleepyHours > 0 else { return [] }
        var candidates = Set(apps.values)
        candidates.remove("com.apple.finder")
        if let track = widgets.track, track.isPlaying { candidates.remove(track.player) }
        let asleep = lastUsed.asleep(
            among: candidates, after: Double(settings.sleepyHours) * 3600, at: WidgetCenter.now)
        return Set(apps.filter { asleep.contains($0.value) }.keys)
    }

    private func refreshRunningApps() {
        noteUse()
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> RunningApp? in
            guard app.activationPolicy == .regular, !app.isTerminated, let bundleID = app.bundleIdentifier,
                let path = app.bundleURL?.path
            else { return nil }
            let name = app.localizedName ?? bundleID
            return RunningApp(pid: app.processIdentifier, bundleID: bundleID, name: name, path: path)
        }
        guard apps != running else { return }
        let gone = running.filter { app in !apps.contains { $0.pid == app.pid } }
        let relieved = gone.filter { heat.heavy.contains($0.pid) }
        running = apps
        if settings.showsRelief {
            for app in relieved {
                if let amount = readings.amounts[app.pid] { onRelief(app.bundleID, amount) }
            }
        }
        onDockChange()
    }

    // MARK: Measuring

    private static var isSavingPower: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
            || IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String?
                == kIOPSBatteryPowerValue
    }

    private func restartReadings() {
        measuring?.cancel()
        measuring = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, !isDockHidden else { return }
                await measure()
                try? await Task.sleep(for: .seconds(Self.isSavingPower ? 5 : 2))
            }
        }
    }

    private func measure() async {
        let (reader, badgeReader) = (processes, badges)
        let pids = running.map(\.pid)
        let wantsBadges = settings.showsBadges
        let (samples, labels) = await Task.detached(priority: .utility) {
            let labels = wantsBadges ? pids.map { ($0, badgeText(from: badgeReader.label(for: $0))) } : []
            return (reader.readAll(), labels)
        }.value
        guard !Task.isCancelled else { return }
        let apps = Dictionary(running.map { ($0.pid, $0.bundleID) }, uniquingKeysWith: { first, _ in first })
        let installed = ProcessInfo.processInfo.physicalMemory
        let memory = memoryByApp(samples, apps: Set(apps.keys))
        heat.update(memory, installed: installed, limit: settings.heavyLimit)
        let heaviest = memory.values.map(\.bytes).max() ?? 0

        var next = Readings(cpuHistory: readings.cpuHistory)
        next.isSavingPower = Self.isSavingPower
        next.asleep = sleepers(apps)
        if settings.sweats {
            next.heat = heat.stages.filter { pid, _ in apps[pid].map(settings.showsMemory(for:)) == true }
        }
        #if DEBUG
            for (pid, id) in apps {
                if pretendAsleep.contains(id) { next.asleep.insert(pid) }
                if let stage = pretendHeat[id] { next.heat[pid] = stage }
            }
        #endif
        for (pid, app) in memory {
            guard let bundleID = apps[pid] else { continue }
            next.amounts[pid] = (app.isApproximate ? "~" : "") + formatBytes(app.bytes)
            guard heat.heavy.contains(pid), settings.showsMemory(for: bundleID) else { continue }
            next.memory[pid] = memoryDisplay(
                for: app, heaviest: heaviest, installed: installed, style: settings.memoryLabel)
        }
        for (pid, label) in labels {
            if let label, let bundleID = apps[pid], settings.showsBadge(for: bundleID) {
                next.badges[pid] = label
            }
        }
        let arrivals = labels.compactMap { pid, _ -> String? in
            guard badgesKnown.contains(pid), isMoreUnread(next.badges[pid], than: readings.badges[pid]) else {
                return nil
            }
            return apps[pid]
        }
        badgesKnown = Set(labels.map(\.0))
        let rates = cpu.update(
            samples, apps: Set(apps.keys), at: Double(DispatchTime.now().uptimeNanoseconds) / 1e9)
        next.busy = Set(rates.filter { $0.value > 0.7 }.keys)
        if let load = systemCPU.read() { next.cpuHistory = (next.cpuHistory + [load]).suffix(30) }
        guard next != readings else { return }
        readings = next
        widgets.refreshStats()
        onReadings()
        if settings.hopsOnUnread { arrivals.forEach(onUnread) }
    }
}
