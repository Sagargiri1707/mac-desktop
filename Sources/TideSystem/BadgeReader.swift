import Foundation

/// Reads the badge each app puts on its Dock icon. Needs no permission and never sees message content.
public struct BadgeReader: Sendable {
    private typealias MakeID = @convention(c) (CFAllocator?, pid_t) -> Unmanaged<CFTypeRef>?
    private typealias CopyItem = @convention(c) (Int32, CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private let makeID: MakeID?
    private let copyItem: CopyItem?

    public init() {
        // Undocumented: how the system shares app badges. If an update removes them, no badges are shown.
        let services = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_NOW)
        makeID = dlsym(services, "_LSASNCreateWithPid").map { unsafeBitCast($0, to: MakeID.self) }
        copyItem = dlsym(services, "_LSCopyApplicationInformationItem").map {
            unsafeBitCast($0, to: CopyItem.self)
        }
    }

    public func label(for pid: Int32) -> String? {
        guard let makeID, let copyItem, let id = makeID(nil, pid)?.takeRetainedValue() else { return nil }
        let currentSession: Int32 = -2
        let item = copyItem(currentSession, id, "StatusLabel" as CFString)?.takeRetainedValue()
        return (item as? [String: Any])?["label"] as? String
    }
}
