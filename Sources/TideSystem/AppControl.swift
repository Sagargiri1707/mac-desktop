import AppKit

/// The parts of a running app that quitting needs. A protocol so tests can stand in for a real app.
@MainActor
public protocol QuittableApp {
    var isTerminated: Bool { get }
    /// Asks the app to quit. It may show a save prompt or refuse.
    @discardableResult func terminate() -> Bool
}

extension NSRunningApplication: QuittableApp {}

@MainActor
public enum AppControl {
    /// Asks an app to quit, and reopens it once it has. Never forces it.
    ///
    /// If the app is still open after `patience`, the user probably cancelled a save prompt, so the restart
    /// is dropped. Returns whether the app was reopened.
    @discardableResult
    public static func restart(
        _ app: some QuittableApp, patience: Duration = .seconds(60), reopen: () -> Void
    ) async -> Bool {
        guard !Task.isCancelled, app.terminate() else { return false }
        let clock = ContinuousClock()
        let deadline = clock.now + patience
        while !app.isTerminated {
            guard clock.now < deadline else { return false }
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return false
            }
        }
        guard !Task.isCancelled else { return false }
        reopen()
        return true
    }

    /// Launches an app or brings it forward, reopening a window if it has none.
    public static func open(path: String) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: path), configuration: configuration)
    }
}
