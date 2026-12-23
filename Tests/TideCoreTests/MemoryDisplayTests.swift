import Testing
import TideCore

private let gigabyte: UInt64 = 1_073_741_824
private func memory(_ pid: Int32, _ bytes: UInt64) -> AppMemory {
    AppMemory(pid: pid, bytes: bytes, isApproximate: false)
}

@Test(arguments: [8, 24] as [UInt64]) func heavyMeansAtLeastTheLimit(installed: UInt64) {
    let total = installed * gigabyte
    var heavy = HeatTracker()
    let apps: [Int32: AppMemory] = [1: memory(1, total * 16 / 100), 2: memory(2, total * 14 / 100)]
    heavy.update(apps, installed: total, limit: 0.15)
    #expect(heavy.heavy == [1])
}

@Test func anAppNearTheLimitDoesNotFlicker() {
    var heavy = HeatTracker()
    func update(_ percent: UInt64) {
        heavy.update([1: memory(1, 100 * gigabyte * percent / 100)], installed: 100 * gigabyte, limit: 0.15)
    }
    update(14)
    #expect(heavy.heavy.isEmpty)
    update(15)
    update(14)
    #expect(heavy.heavy == [1])
    update(13)
    #expect(heavy.heavy.isEmpty)
}

@Test func labelsAndLevels() {
    let app = memory(1, 3_800_000_000)
    let amount = memoryDisplay(
        for: app, heaviest: 7_600_000_000, installed: 24 * gigabyte, style: .amount)
    #expect(amount == MemoryDisplay(level: 0.5, label: "3.5 GB"))
    let percent = memoryDisplay(for: app, heaviest: 3_800_000_000, installed: 24 * gigabyte, style: .percent)
    #expect(percent.label == "15%" && percent.level == 1)
    #expect(formatBytes(820 * 1_048_576) == "820 MB")
    #expect(formatBytes(1023 * 1_048_576) == "1.0 GB")
}
