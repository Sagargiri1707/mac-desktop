import AppKit
import TideCore
import TideSystem

/// Finished icons, drawn off the main thread and kept until their style changes.
final class IconCache {
    private struct Key: Hashable {
        let path: String
        let style: IconStyle
    }

    private let renderer: IconRenderer
    private var images: [Key: CGImage] = [:]
    private var waiting: [Key: [(CGImage) -> Void]] = [:]
    /// Nil for an icon that cannot be taken apart, so it is not tried again.
    private var parts: [Key: IconParts?] = [:]
    private var waitingForParts: [Key: [(IconParts) -> Void]] = [:]

    init(renderer: IconRenderer) {
        self.renderer = renderer
    }

    /// Calls back at once when the icon is ready, or later when it has been drawn.
    func icon(path: String, style: IconStyle, then use: @escaping (CGImage) -> Void) {
        let key = Key(path: path, style: style)
        if let image = images[key] { return use(image) }
        waiting[key, default: []].append(use)
        guard waiting[key]?.count == 1 else { return }
        let renderer = renderer
        Task {
            let image = await Task.detached(priority: .userInitiated) {
                renderer.render(path: path, style: style)
            }.value
            let callbacks = waiting.removeValue(forKey: key) ?? []
            guard let image else { return }
            // Dragging a colour slider makes many styles; keep the cache from growing without end.
            if images.count > 160 { images.removeAll() }
            images[key] = image
            for callback in callbacks { callback(image) }
        }
    }

    /// The icon taken apart for moving. Never calls back when that is not possible.
    func parts(
        path: String, style: IconStyle, motion: LivingIcon.Motion, then use: @escaping (IconParts) -> Void
    ) {
        let key = Key(path: path, style: style)
        if let known = parts[key] {
            if let known { use(known) }
            return
        }
        waitingForParts[key, default: []].append(use)
        guard waitingForParts[key]?.count == 1 else { return }
        let renderer = renderer
        Task {
            let made = await Task.detached(priority: .userInitiated) {
                renderer.split(path: path, style: style, motion: motion)
            }.value
            let callbacks = waitingForParts.removeValue(forKey: key) ?? []
            if parts.count > 60 { parts.removeAll() }
            parts.updateValue(made, forKey: key)
            if let made { for callback in callbacks { callback(made) } }
        }
    }
}
