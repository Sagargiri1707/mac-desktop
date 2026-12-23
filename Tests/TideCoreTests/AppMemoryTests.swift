import Testing
import TideCore

private func sample(_ pid: Int32, parent: Int32 = 1, owner: Int32? = nil, bytes: UInt64) -> ProcessSample {
    ProcessSample(pid: pid, parent: parent, owner: owner, bytes: bytes, cpuNanoseconds: 0)
}

@Test func helpersCountTowardsTheirApp() {
    let samples = [
        sample(10, owner: 10, bytes: 100), sample(11, owner: 10, bytes: 50), sample(20, owner: 20, bytes: 7),
    ]
    let result = memoryByApp(samples, apps: [10, 20])
    #expect(result[10] == AppMemory(pid: 10, bytes: 150, isApproximate: false))
    #expect(result[20]?.bytes == 7)
}

@Test func withoutOwnersFallsBackToParentsAndSaysSo() {
    let samples = [
        sample(10, bytes: 100), sample(11, parent: 10, bytes: 50), sample(12, parent: 11, bytes: 25),
    ]
    #expect(memoryByApp(samples, apps: [10])[10] == AppMemory(pid: 10, bytes: 175, isApproximate: true))
}

@Test func anUnreadableAppHasNoValue() {
    #expect(memoryByApp([sample(11, owner: 10, bytes: 50)], apps: [10])[10] == nil)
}

@Test func anAppStartedByAnotherAppKeepsItsOwnTotal() {
    let samples = [sample(10, owner: 10, bytes: 100), sample(20, parent: 10, owner: 10, bytes: 30)]
    let result = memoryByApp(samples, apps: [10, 20])
    #expect(result[10]?.bytes == 100)
    #expect(result[20]?.bytes == 30)
}

@Test func aLoopInParentRecordsDoesNotHang() {
    let samples = [sample(11, parent: 12, bytes: 1), sample(12, parent: 11, bytes: 1)]
    #expect(memoryByApp(samples, apps: [10]).isEmpty)
}
