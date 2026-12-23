import Foundation

public enum MemoryLabel: String, Codable, CaseIterable, Sendable {
    case amount, percent
}

/// Per-app switches. Each one turns something off that is on for the whole Dock.
public struct AppOverride: Codable, Equatable, Sendable {
    public var hidesMemory = false
    public var stopsAnimation = false
    public var hidesBadge = false

    public init() {}
}

public struct DockSettings: Codable, Equatable, Sendable {
    public static let heavyLimits = 0.05...0.5
    public static let iconSizes = 32.0...96.0
    public static let sleepyChoices = [0, 1, 3, 8]
    public static let magnifications = 1.0...2.2

    public var iconSize = 54.0
    public var magnification = 1.5
    public var autoHide = false
    /// The thin line around the Dock.
    public var showsBorder = true
    /// Apps, widgets, open apps and Trash each get a box, instead of sharing one bar.
    public var splitsBoxes = true
    public var replaceAppleDock = false
    public var showsMemory = true
    /// Puts a face on apps as they heat up.
    public var sweats = true
    public var memoryLabel = MemoryLabel.amount
    /// Share of installed memory at which an app counts as heavy.
    public var heavyLimit = 0.15
    public var animates = true
    /// Finder, Chrome, Claude and other popular apps get icons that move.
    public var livingIcons = true
    /// Apps that keep their normal icon all the same.
    public var stillIcons: Set<String> = []
    /// Water drains and steam rises when a heavy app quits.
    public var showsRelief = true
    /// Hours without use before an app dims and dozes. Zero turns it off.
    public var sleepyHours = 3
    public var hopsOnUnread = true
    public var glowsWithMusic = true
    public var livingWeather = true
    public var vibe = Vibe.auto
    public var herd = Herd()
    public var showsBadges = true
    public var overrides: [String: AppOverride] = [:]

    public init() {}

    public func showsMemory(for bundleID: String) -> Bool {
        showsMemory && overrides[bundleID]?.hidesMemory != true
    }

    public func animates(_ bundleID: String) -> Bool {
        animates && overrides[bundleID]?.stopsAnimation != true
    }

    public func livingMotion(for bundleID: String) -> LivingIcon.Motion? {
        guard livingIcons, animates(bundleID), !stillIcons.contains(bundleID) else { return nil }
        return LivingIcon.motion(of: bundleID)
    }

    public func showsBadge(for bundleID: String) -> Bool {
        showsBadges && overrides[bundleID]?.hidesBadge != true
    }
}

/// The arrangement before the last Tidy.
public struct TidyUndo: Codable, Equatable, Sendable {
    public var layoutID: UUID
    public var items: [PinnedItem]
}

/// Everything Tide saves.
public struct Config: Codable, Equatable, Sendable {
    public var version = 1
    public private(set) var layouts: [Layout]
    public private(set) var activeLayoutID: UUID
    public var styles: [String: IconStyle] = [:]
    public var theme = ThemeID.clear
    /// Takes over between sunset and sunrise.
    public var nightTheme: ThemeID?
    /// Redraws every icon that has no style of its own.
    public var art: ArtStyle?
    public var hasChosenTheme = false
    public var settings = DockSettings()
    public var widgets = WidgetSettings()
    public var breaks = BreakReminder.presets
    public var breakSound = true
    public private(set) var tidyUndo: TidyUndo?

    public init(items: [PinnedItem] = []) {
        let first = Layout(name: "Everyday", items: items, shortcutDigit: 1)
        layouts = [first]
        activeLayoutID = first.id
    }

    public var activeLayout: Layout {
        get { layouts.first { $0.id == activeLayoutID } ?? layouts[0] }
        set { update(newValue) }
    }

    public mutating func update(_ layout: Layout) {
        guard let index = layouts.firstIndex(where: { $0.id == layout.id }) else { return }
        layouts[index] = layout
    }

    public mutating func activate(_ id: UUID) {
        if layouts.contains(where: { $0.id == id }) { activeLayoutID = id }
    }

    /// Adds a layout, optionally copying another one's items.
    @discardableResult
    public mutating func addLayout(named name: String, copying source: Layout? = nil) -> Layout {
        let used = Set(layouts.compactMap(\.shortcutDigit))
        let items = (source?.items ?? []).map { PinnedItem($0.kind) }
        let layout = Layout(
            name: name, color: RGBA.layoutColors[layouts.count % RGBA.layoutColors.count], items: items,
            shortcutDigit: (1...9).first { !used.contains($0) })
        layouts.append(layout)
        return layout
    }

    /// Removes a layout. The last one always stays.
    public mutating func deleteLayout(_ id: UUID) {
        guard layouts.count > 1 else { return }
        layouts.removeAll { $0.id == id }
        if activeLayoutID == id { activeLayoutID = layouts[0].id }
        if tidyUndo?.layoutID == id { tidyUndo = nil }
    }

    public mutating func applyTidy(_ items: [PinnedItem]) {
        tidyUndo = TidyUndo(layoutID: activeLayoutID, items: activeLayout.items)
        activeLayout.items = items
    }

    /// Undo belongs to the layout that was tidied.
    public var canUndoTidy: Bool { tidyUndo?.layoutID == activeLayoutID }

    /// Brings back the old order. Items pinned or removed since then stay that way.
    public mutating func undoTidy() {
        guard let undo = tidyUndo, var layout = layouts.first(where: { $0.id == undo.layoutID }) else {
            return
        }
        let kept = Set(layout.items.map(\.id))
        let old = Set(undo.items.map(\.id))
        layout.items =
            undo.items.filter { $0.kind == .spacer || kept.contains($0.id) }
            + layout.items.filter { $0.kind != .spacer && !old.contains($0.id) }
        update(layout)
        tidyUndo = nil
    }

    var isUsable: Bool {
        !layouts.isEmpty && layouts.contains { $0.id == activeLayoutID }
    }
}
