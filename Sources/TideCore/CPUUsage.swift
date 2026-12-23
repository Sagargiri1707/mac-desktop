/// Turns running totals of CPU time into a rate. One full core is 1.0.
public struct CPUUsage: Sendable {
    private var last: [Int32: UInt64] = [:]
    private var lastTime: Double?

    public init() {}

    /// Empty the first time, because a rate needs two readings.
    public mutating func update(_ samples: [ProcessSample], apps: Set<Int32>, at time: Double) -> [Int32:
        Double]
    {
        let current = Dictionary(
            samples.map { ($0.pid, $0.cpuNanoseconds) }, uniquingKeysWith: { first, _ in first })
        defer {
            last = current
            lastTime = time
        }
        guard let lastTime, time > lastTime else { return [:] }
        return groupByApp(samples, apps: apps).mapValues { group in
            // Per process, so a helper that starts or stops between readings cannot skew the app's rate.
            let used = group.reduce(0.0) { sum, sample in
                guard let before = last[sample.pid], sample.cpuNanoseconds >= before else { return sum }
                return sum + Double(sample.cpuNanoseconds - before)
            }
            return used / 1_000_000_000 / (time - lastTime)
        }
    }
}
