import Foundation

/// The groups Tidy sorts apps into, in Dock order.
public enum AppGroup: Int, CaseIterable, Comparable, Sendable {
    case everyday, communication, work, development, creative, media, games, other

    public static func < (a: AppGroup, b: AppGroup) -> Bool { a.rawValue < b.rawValue }

    public var name: String {
        switch self {
        case .everyday: "Everyday"
        case .communication: "Communication"
        case .work: "Work"
        case .development: "Development"
        case .creative: "Creative"
        case .media: "Media"
        case .games: "Games"
        case .other: "Other"
        }
    }

    /// - Parameter category: the category the app declares, such as "public.app-category.music".
    public init(category: String?) {
        let name = category?.replacingOccurrences(of: "public.app-category.", with: "") ?? ""
        self =
            switch name {
            case "social-networking": .communication
            case "business", "productivity", "finance", "education", "reference": .work
            case "developer-tools": .development
            case "graphics-design", "photography": .creative
            case "music", "video", "entertainment", "news", "books": .media
            case "utilities", "lifestyle", "travel", "weather", "healthcare-fitness", "medical", "sports":
                .everyday
            default: name.hasSuffix("games") ? .games : .other
            }
    }
}

/// Pinned items grouped by category, with a spacer between groups, then folders, then widgets. Apps keep their
/// order inside each group. Existing spacers are replaced. Widgets need no spacer when they have their own box.
public func tidied(
    _ items: [PinnedItem], splitsBoxes: Bool = false,
    group: (_ bundleID: String, _ path: String) -> AppGroup
) -> [PinnedItem] {
    var groups: [AppGroup: [PinnedItem]] = [:]
    var folders: [PinnedItem] = []
    var widgets: [PinnedItem] = []
    for item in items {
        switch item.kind {
        case .app(let bundleID, let path): groups[group(bundleID, path), default: []].append(item)
        case .folder: folders.append(item)
        case .widget: widgets.append(item)
        case .spacer: break
        }
    }
    let sections =
        groups.keys.sorted().compactMap { groups[$0] }
        + [folders, splitsBoxes ? [] : widgets].filter { !$0.isEmpty }
    let arranged = Array(sections.joined(separator: [PinnedItem(.spacer)])).map { item in
        // Every spacer needs its own identity.
        item.kind == .spacer ? PinnedItem(.spacer) : item
    }
    return splitsBoxes ? arranged + widgets : arranged
}
