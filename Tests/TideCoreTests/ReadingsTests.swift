import Testing
import TideCore

@Test(arguments: [
    ("7", "7"), ("99", "99"), ("100", "99+"), ("1,204", "99+"), ("•", "•"), ("new!", "new!"),
    ("mentions", "•"),
]) func badgesShowNumbersDotsAndShortText(label: String, shown: String) {
    #expect(badgeText(from: label) == shown)
}

@Test func emptyBadgesShowNothing() {
    #expect(badgeText(from: nil) == nil)
    #expect(badgeText(from: "") == nil)
    #expect(badgeText(from: "0") == nil)
}

private func sample(_ pid: Int32, owner: Int32, cpu: UInt64) -> ProcessSample {
    ProcessSample(pid: pid, parent: 1, owner: owner, bytes: 1, cpuNanoseconds: cpu)
}

@Test func cpuNeedsTwoReadingsAndSumsHelpers() {
    var usage = CPUUsage()
    let first = [sample(1, owner: 1, cpu: 0), sample(2, owner: 1, cpu: 500)]
    #expect(usage.update(first, apps: [1], at: 10).isEmpty)
    let second = [sample(1, owner: 1, cpu: 1_000_000_000), sample(2, owner: 1, cpu: 1_000_000_500)]
    #expect(usage.update(second, apps: [1], at: 12) == [1: 1.0])
}

@Test func helpersComingAndGoingDoNotSkewCPU() {
    var usage = CPUUsage()
    _ = usage.update([sample(1, owner: 1, cpu: 0), sample(2, owner: 1, cpu: 9_000)], apps: [1], at: 0)
    let next = [sample(1, owner: 1, cpu: 0), sample(3, owner: 1, cpu: 8_000_000_000)]
    #expect(usage.update(next, apps: [1], at: 1) == [1: 0])
    #expect(usage.update([], apps: [1], at: 2).isEmpty)
}
