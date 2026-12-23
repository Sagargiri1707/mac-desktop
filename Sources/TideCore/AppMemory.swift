/// Memory used by one app, including its helper processes.
public struct AppMemory: Equatable, Sendable {
    public let pid: Int32
    public let bytes: UInt64
    /// True when helpers were matched by parent process instead of by the system's own record.
    public let isApproximate: Bool

    public init(pid: Int32, bytes: UInt64, isApproximate: Bool) {
        self.pid = pid
        self.bytes = bytes
        self.isApproximate = isApproximate
    }
}

/// One reading of one process.
public struct ProcessSample: Equatable, Sendable {
    public let pid: Int32
    public let parent: Int32
    /// The app the system holds responsible for this process, when known.
    public let owner: Int32?
    public let bytes: UInt64
    public let cpuNanoseconds: UInt64

    public init(pid: Int32, parent: Int32, owner: Int32?, bytes: UInt64, cpuNanoseconds: UInt64) {
        self.pid = pid
        self.parent = parent
        self.owner = owner
        self.bytes = bytes
        self.cpuNanoseconds = cpuNanoseconds
    }
}

/// Finds which app each process belongs to. Processes belonging to no listed app are left out.
public func groupByApp(_ samples: [ProcessSample], apps: Set<Int32>) -> [Int32: [ProcessSample]] {
    let parents = Dictionary(samples.map { ($0.pid, $0.parent) }, uniquingKeysWith: { first, _ in first })
    var groups: [Int32: [ProcessSample]] = [:]
    for sample in samples {
        guard let app = appOwning(sample, apps: apps, parents: parents) else { continue }
        groups[app, default: []].append(sample)
    }
    return groups
}

private func appOwning(_ sample: ProcessSample, apps: Set<Int32>, parents: [Int32: Int32]) -> Int32? {
    if apps.contains(sample.pid) { return sample.pid }
    if let owner = sample.owner { return apps.contains(owner) ? owner : nil }
    var current = sample.parent
    // Bounded, so a loop in the parent records cannot hang us.
    for _ in 0..<32 where current > 1 {
        if apps.contains(current) { return current }
        guard let next = parents[current] else { return nil }
        current = next
    }
    return nil
}

/// Totals per app. An app whose main process could not be read is missing, never zero.
public func memoryByApp(_ samples: [ProcessSample], apps: Set<Int32>) -> [Int32: AppMemory] {
    var result: [Int32: AppMemory] = [:]
    for (app, group) in groupByApp(samples, apps: apps) where group.contains(where: { $0.pid == app }) {
        result[app] = AppMemory(
            pid: app,
            bytes: group.reduce(0) { $0 + $1.bytes },
            isApproximate: group.contains { $0.pid != app && $0.owner == nil }
        )
    }
    return result
}
