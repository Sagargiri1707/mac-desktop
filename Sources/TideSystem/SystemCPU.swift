import Darwin

/// Share of all CPU cores in use between two readings, from 0 to 1.
public struct SystemCPU: Sendable {
    private var last: (busy: UInt64, total: UInt64)?

    public init() {}

    public mutating func read() -> Double? {
        var info = host_cpu_load_info()
        let words = MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(words)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: words) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        let busy = UInt64(user) + UInt64(system) + UInt64(nice)
        let now = (busy: busy, total: busy + UInt64(idle))
        defer { last = now }
        guard let last, now.total > last.total, now.busy >= last.busy else { return nil }
        return Double(now.busy - last.busy) / Double(now.total - last.total)
    }
}
