import CoreGraphics
import Testing

@testable import TideCore

private let screen = CGSize(width: 1512, height: 982)
private let desktop = WindowFacts(level: -603, frame: CGRect(origin: .zero, size: screen))

private func isFull(_ windows: [WindowFacts]) -> Bool {
    isFullScreen(windows, screen: screen, desktopLevel: -603)
}

private func window(_ x: Double, _ y: Double, _ width: Double, _ height: Double, alpha: Double = 1)
    -> WindowFacts
{
    WindowFacts(level: 0, frame: CGRect(x: x, y: y, width: width, height: height), alpha: alpha)
}

@Test func aFullScreenAppOrSplitViewIsRecognised() {
    #expect(isFull([window(0, 33, 1512, 949)]))
    #expect(isFull([window(0, 0, 1512, 982)]))
    #expect(isFull([window(0, 33, 750, 949), window(762, 33, 750, 949)]))
}

@Test func ordinaryWindowsAreNotFullScreen() {
    #expect(!isFull([desktop, window(0, 33, 1512, 949)]))
    #expect(!isFull([desktop]))
    #expect(!isFull([]))
    // No desktop icons at all, and a window that floats.
    #expect(!isFull([window(200, 100, 800, 500)]))
    #expect(!isFull([window(0, 33, 1512, 949, alpha: 0)]))
}

@Test func aNeighbouringSpaceSlidingAwayDoesNotCount() {
    let gone = WindowFacts(level: -603, frame: CGRect(x: -1500, y: 0, width: 1512, height: 982))
    #expect(isFull([gone, window(12, 33, 1512, 949)]))
}
