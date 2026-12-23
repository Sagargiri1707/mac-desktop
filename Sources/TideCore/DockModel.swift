import Foundation

/// Something the user keeps in a layout.
public struct PinnedItem: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: Codable, Equatable, Sendable {
        case app(bundleID: String, path: String)
        case folder(path: String)
        case spacer
        case widget(kind: WidgetKind)
    }

    public var id: UUID
    public var kind: Kind

    public init(id: UUID = UUID(), _ kind: Kind) {
        self.id = id
        self.kind = kind
    }

    public var isWidget: Bool {
        if case .widget = kind { return true }
        return false
    }

    public var bundleID: String? {
        if case .app(let bundleID, _) = kind { return bundleID }
        return nil
    }
}

public struct RunningApp: Equatable, Sendable {
    public let pid: Int32
    public let bundleID: String
    public let name: String
    public let path: String

    public init(pid: Int32, bundleID: String, name: String, path: String) {
        self.pid = pid
        self.bundleID = bundleID
        self.name = name
        self.path = path
    }
}

/// The boxes of a split Dock, in order.
public enum TileGroup: CaseIterable, Sendable {
    case apps, widgets, running, trash
}

/// One thing drawn in the Dock.
public struct Tile: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        case app(bundleID: String, path: String, pid: Int32?)
        case folder(path: String)
        case spacer
        case divider
        case trash
        case widget(WidgetKind)
    }

    /// Stable while the tile moves, so the view can animate it.
    public let id: String
    public let kind: Kind
    public let pinnedID: UUID?

    public init(id: String, kind: Kind, pinnedID: UUID? = nil) {
        self.id = id
        self.kind = kind
        self.pinnedID = pinnedID
    }

    /// The box this tile belongs to. Nil for what stands between boxes.
    public var group: TileGroup? {
        switch kind {
        case .divider: nil
        case .trash: .trash
        case .widget: .widgets
        case .app, .folder, .spacer: pinnedID == nil ? .running : .apps
        }
    }

    /// Width relative to an app icon.
    public var widthUnits: Double {
        switch kind {
        case .app, .folder, .trash: 1
        case .spacer: 0.45
        case .divider: 0.35
        case .widget(let kind): kind.widthUnits
        }
    }

    public var bundleID: String? {
        if case .app(let bundleID, _, _) = kind { return bundleID }
        return nil
    }

    public var pid: Int32? {
        if case .app(_, _, let pid) = kind { return pid }
        return nil
    }
}

/// Pinned items, then running apps that are not pinned, then Trash. In a split Dock, widgets follow the other
/// pinned items in a box of their own.
public func makeTiles(pinned: [PinnedItem], running: [RunningApp], splitsBoxes: Bool = false) -> [Tile] {
    let runningByID = Dictionary(running.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
    var seen: Set<String> = []
    var tiles: [Tile] = []
    for item in pinned {
        switch item.kind {
        case .app(let bundleID, let path):
            guard seen.insert(bundleID).inserted else { continue }
            let kind = Tile.Kind.app(bundleID: bundleID, path: path, pid: runningByID[bundleID]?.pid)
            tiles.append(Tile(id: "app:" + bundleID, kind: kind, pinnedID: item.id))
        case .folder(let path):
            tiles.append(Tile(id: "pin:" + item.id.uuidString, kind: .folder(path: path), pinnedID: item.id))
        case .spacer:
            tiles.append(Tile(id: "pin:" + item.id.uuidString, kind: .spacer, pinnedID: item.id))
        case .widget(let kind):
            tiles.append(Tile(id: "pin:" + item.id.uuidString, kind: .widget(kind), pinnedID: item.id))
        }
    }
    if splitsBoxes {
        let widgets = tiles.filter { $0.group == .widgets }
        tiles.removeAll { $0.group == .widgets }
        if !tiles.isEmpty && !widgets.isEmpty { tiles.append(Tile(id: "divider:widgets", kind: .divider)) }
        tiles += widgets
    }
    let extras = running.filter { seen.insert($0.bundleID).inserted }
    if !extras.isEmpty && !tiles.isEmpty { tiles.append(Tile(id: "divider:running", kind: .divider)) }
    tiles += extras.map {
        Tile(id: "app:" + $0.bundleID, kind: .app(bundleID: $0.bundleID, path: $0.path, pid: $0.pid))
    }
    if !tiles.isEmpty { tiles.append(Tile(id: "divider:trash", kind: .divider)) }
    tiles.append(Tile(id: "trash", kind: .trash))
    return tiles
}
