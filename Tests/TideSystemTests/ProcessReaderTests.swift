import Foundation
import Testing
import TideCore

@testable import TideSystem

private func withChild(_ body: (Int32) throws -> Void) throws {
    let child = Process()
    child.executableURL = URL(fileURLWithPath: "/bin/sleep")
    child.arguments = ["30"]
    try child.run()
    defer { child.terminate() }
    try body(child.processIdentifier)
}

@Test func readsThisProcessAndARealChild() throws {
    try withChild { child in
        let samples = ProcessReader().readAll()
        let me = getpid()
        #expect(samples.first { $0.pid == me }.map { $0.bytes > 1_000_000 } == true)
        #expect(samples.first { $0.pid == child }?.parent == me)
    }
}

@Test func fallbackCountsARealChildTowardsItsParent() throws {
    try withChild { child in
        let samples = ProcessReader(matchHelpersBySystem: false).readAll()
        let me = getpid()
        let parts = samples.filter { $0.pid == me || $0.pid == child }.reduce(0) { $0 + $1.bytes }
        let total = try #require(memoryByApp(samples, apps: [me])[me])
        #expect(total.isApproximate)
        #expect(total.bytes >= parts)
    }
}
