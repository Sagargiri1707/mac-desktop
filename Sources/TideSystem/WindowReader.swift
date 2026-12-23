import CoreGraphics
import Foundation
import TideCore

public enum WindowReader {
    /// Reads only positions and levels, which needs no permission.
    public static func isMainScreenFull() -> Bool {
        let list =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
        let windows = list.compactMap { window -> WindowFacts? in
            guard let level = window[kCGWindowLayer] as? Int,
                let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return WindowFacts(level: level, frame: frame, alpha: window[kCGWindowAlpha] as? Double ?? 1)
        }
        return isFullScreen(
            windows, screen: CGDisplayBounds(CGMainDisplayID()).size,
            desktopLevel: Int(CGWindowLevelForKey(.desktopIconWindow)))
    }
}
