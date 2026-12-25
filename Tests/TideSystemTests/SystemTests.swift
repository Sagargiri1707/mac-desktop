import CoreGraphics
import Foundation
import ImageIO
import Testing
import TideCore
import UniformTypeIdentifiers

@testable import TideSystem

@Test func busyProcessMatchesWhatTheSystemReports() throws {
    let busy = Process()
    busy.executableURL = URL(fileURLWithPath: "/usr/bin/yes")
    busy.standardOutput = FileHandle(forWritingAtPath: "/dev/null")
    try busy.run()
    defer { busy.terminate() }
    let pid = busy.processIdentifier
    Thread.sleep(forTimeInterval: 0.3)
    var usage = CPUUsage()
    let clock = { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
    let (start, used) = (clock(), try reportedCPU(pid))
    _ = usage.update(ProcessReader().readAll(), apps: [pid], at: start)
    Thread.sleep(forTimeInterval: 1.5)
    let rates = usage.update(ProcessReader().readAll(), apps: [pid], at: clock())
    let rate = try #require(rates[pid])
    // Compared with what `ps` reports, because on a loaded Mac no process gets a whole core.
    let expected = (try reportedCPU(pid) - used) / (clock() - start)
    #expect(expected > 0.05)
    #expect(abs(rate - expected) < 0.15)
}

/// CPU seconds used so far, according to `ps`.
private func reportedCPU(_ pid: Int32) throws -> Double {
    let (ps, output) = (Process(), Pipe())
    ps.executableURL = URL(fileURLWithPath: "/bin/ps")
    ps.arguments = ["-o", "cputime=", "-p", "\(pid)"]
    ps.standardOutput = output
    try ps.run()
    let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":").compactMap {
        Double($0)
    }
    return parts.reduce(0) { $0 * 60 + $1 }
}

@Test func systemCPUNeedsTwoReadings() throws {
    var cpu = SystemCPU()
    #expect(cpu.read() == nil)
    Thread.sleep(forTimeInterval: 0.3)
    let second = cpu.read()
    let value = try #require(second)
    #expect((0...1).contains(value))
}

@Test func badgeReadingIsQuickAndHandlesUnknownProcesses() {
    let reader = BadgeReader()
    #expect(reader.label(for: getpid()) == nil)
    let start = ContinuousClock.now
    for _ in 0..<20 { _ = reader.label(for: getpid()) }
    #expect(ContinuousClock.now - start < .milliseconds(50))
}

@MainActor
private final class FakeApp: QuittableApp {
    var isTerminated = false
    var agrees = true
    func terminate() -> Bool {
        if agrees { Task { isTerminated = true } }
        return true
    }
}

@MainActor
@Test func restartReopensOnlyAfterTheAppCloses() async {
    let app = FakeApp()
    var closedFirst = false
    #expect(await AppControl.restart(app) { closedFirst = app.isTerminated })
    #expect(closedFirst)
    let refusing = FakeApp()
    refusing.agrees = false
    var reopened = false
    #expect(await !AppControl.restart(refusing, patience: .milliseconds(200)) { reopened = true })
    #expect(!reopened)
}

@MainActor
@Test func cancelledRestartDoesNotQuitOrReopenTheApp() async {
    let app = FakeApp()
    var reopened = false
    let task = Task { @MainActor in
        await AppControl.restart(app) { reopened = true }
    }
    task.cancel()
    #expect(await !task.value)
    #expect(!app.isTerminated)
    #expect(!reopened)
}

@Test(arguments: [UTType.png, .jpeg, .heic, .icns]) func storesEverySupportedImage(type: UTType) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let context = try #require(
        CGContext(
            data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
    let file = folder.appendingPathComponent("in.bin")
    let output = try #require(
        CGImageDestinationCreateWithURL(file as CFURL, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(output, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(output))
    let storage = IconStorage(folder: folder.appendingPathComponent("Icons"))
    let name = try storage.add(file)
    #expect(storage.image(named: name)?.width == 128)
    storage.removeAll(except: [])
    #expect(storage.image(named: name) == nil)
}

@Test func otherFilesAreRefused() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
    try Data("not an image".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    #expect(throws: IconError.self) { try IconStorage(folder: file.deletingLastPathComponent()).add(file) }
}
