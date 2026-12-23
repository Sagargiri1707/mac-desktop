import Darwin
import Foundation
import TideCore

/// Reads memory and CPU time for every process this user may inspect. Needs no permission.
public struct ProcessReader: Sendable {
    private typealias OwnerFunction = @convention(c) (pid_t) -> pid_t
    private let owner: OwnerFunction?

    /// - Parameter matchHelpersBySystem: pass false to test the parent-process fallback.
    public init(matchHelpersBySystem: Bool = true) {
        // Undocumented: gives the app responsible for a helper process, as Activity Monitor shows it.
        // If a macOS update removes it, `owner` is nil and grouping falls back to parent processes.
        let anyImage = UnsafeMutableRawPointer(bitPattern: -2)
        let symbol = dlsym(anyImage, "responsibility_get_pid_responsible_for_pid")
        owner = matchHelpersBySystem ? symbol.map { unsafeBitCast($0, to: OwnerFunction.self) } : nil
    }

    public func readAll() -> [ProcessSample] {
        let expected = proc_listallpids(nil, 0)
        guard expected > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(expected) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(Int(max(count, 0))).compactMap(read)
    }

    private func read(_ pid: pid_t) -> ProcessSample? {
        guard pid > 0 else { return nil }
        var usage = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        guard status == 0 else { return nil }
        var info = proc_bsdshortinfo()
        let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        let read = proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size)
        let responsible = owner?(pid)
        return ProcessSample(
            pid: pid,
            parent: read == size ? pid_t(info.pbsi_ppid) : 0,
            owner: responsible.flatMap { $0 > 0 ? $0 : nil },
            bytes: usage.ri_phys_footprint,
            cpuNanoseconds: Self.nanoseconds(usage.ri_user_time + usage.ri_system_time)
        )
    }

    /// Process times are in the CPU's own clock units, which are not nanoseconds on Apple silicon.
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    private static func nanoseconds(_ ticks: UInt64) -> UInt64 {
        UInt64(Double(ticks) * Double(timebase.numer) / Double(timebase.denom))
    }
}
