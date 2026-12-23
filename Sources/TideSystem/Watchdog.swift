import Dispatch
import Foundation

/// Restores Apple's Dock if Tide disappears without doing it. Runs as a separate process.
public enum Watchdog {
    @discardableResult
    public static func launch(executable: URL, watching pid: Int32, settings: AppleDockSettings) throws
        -> Process
    {
        let process = Process()
        process.executableURL = executable
        process.arguments = [String(pid), settings.snapshotFile.path, settings.domain]
        try process.run()
        return process
    }

    /// The helper's whole job. Returns when the watched process has gone and its Dock is restored.
    public static func run(arguments: [String]) -> Bool {
        guard arguments.count == 4, let pid = Int32(arguments[1]) else { return false }
        let settings = AppleDockSettings(
            domain: arguments[3], snapshotFile: URL(fileURLWithPath: arguments[2]))
        let gone = DispatchSemaphore(value: 0)
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global())
        source.setEventHandler { gone.signal() }
        source.resume()
        // It may have exited before the source was ready.
        if kill(pid, 0) == 0 { gone.wait() }
        source.cancel()
        settings.restore(ifOwnedBy: pid)
        return true
    }
}
