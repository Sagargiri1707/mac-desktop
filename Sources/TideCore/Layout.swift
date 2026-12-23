import Foundation

/// A named set of pinned items.
public struct Layout: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var color: RGBA
    public var items: [PinnedItem]
    /// The digit used with Control-Option to switch to this layout.
    public var shortcutDigit: Int?

    public init(
        id: UUID = UUID(), name: String, color: RGBA = .layoutColors[0], items: [PinnedItem] = [],
        shortcutDigit: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.color = color
        self.items = items
        self.shortcutDigit = shortcutDigit
    }

    /// Pins an item at a position. An app already in the layout is moved instead of repeated.
    public mutating func pin(_ item: PinnedItem, at index: Int) {
        if let bundleID = item.bundleID, let old = items.firstIndex(where: { $0.bundleID == bundleID }) {
            move(items[old].id, to: index)
        } else {
            items.insert(item, at: min(max(index, 0), items.count))
        }
    }

    /// Moves an item so that it ends up at `index`.
    public mutating func move(_ id: UUID, to index: Int) {
        guard let old = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: old)
        items.insert(item, at: min(max(index, 0), items.count))
    }

    public var spacerCount: Int { items.count { $0.kind == .spacer } }

    public mutating func removeSpacers() { items.removeAll { $0.kind == .spacer } }

    /// Moves an item past its neighbour, if it has one on that side. In a split Dock, widgets and other items
    /// are not neighbours.
    public mutating func nudge(_ id: UUID, by step: Int, splitsBoxes: Bool = false) {
        guard let index = items.firstIndex(where: { $0.id == id }),
            let next = neighbour(of: index, step, splitsBoxes)
        else { return }
        items.swapAt(index, next)
    }

    public func canNudge(_ id: UUID, by step: Int, splitsBoxes: Bool = false) -> Bool {
        items.firstIndex { $0.id == id }.flatMap { neighbour(of: $0, step, splitsBoxes) } != nil
    }

    private func neighbour(of index: Int, _ step: Int, _ splitsBoxes: Bool) -> Int? {
        stride(from: index + step, to: step > 0 ? items.count : -1, by: step).first {
            !splitsBoxes || items[$0].isWidget == items[index].isWidget
        }
    }

    /// Puts an item next to another one. `before` wins when both are given.
    public mutating func place(_ id: UUID, after: UUID?, before: UUID?) {
        guard let old = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: old)
        if let next = items.firstIndex(where: { $0.id == before }) {
            items.insert(item, at: next)
        } else if let previous = items.firstIndex(where: { $0.id == after }) {
            items.insert(item, at: previous + 1)
        } else {
            items.insert(item, at: old)
        }
    }

    public mutating func unpin(_ id: UUID) {
        items.removeAll { $0.id == id }
    }
}
