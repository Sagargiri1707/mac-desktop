import CoreGraphics

/// What macOS tells every app about a window on screen. Holds no title and no contents.
public struct WindowFacts: Equatable, Sendable {
    public var level: Int
    /// Measured from the top left corner of the main screen.
    public var frame: CGRect
    public var alpha: Double

    public init(level: Int, frame: CGRect, alpha: Double = 1) {
        self.level = level
        self.frame = frame
        self.alpha = alpha
    }
}

/// True when a full-screen app or a Split View fills the main screen.
///
/// The desktop with its icons is missing from such a space. An app must also reach the bottom edge, so that a
/// Mac without desktop icons is not mistaken for one.
public func isFullScreen(_ windows: [WindowFacts], screen: CGSize, desktopLevel: Int) -> Bool {
    let screen = CGRect(origin: .zero, size: screen)
    let hasDesktop = windows.contains {
        $0.level == desktopLevel && $0.frame.intersection(screen).width > screen.width / 2
    }
    return !hasDesktop
        && windows.contains {
            $0.level == 0 && $0.alpha > 0 && abs($0.frame.maxY - screen.maxY) < 2
                && $0.frame.height > screen.height * 0.6
                && $0.frame.intersection(screen).width > screen.width * 0.15
        }
}
