import Foundation

/// What a heavy app's icon shows.
public struct MemoryDisplay: Equatable, Sendable {
    /// From 0 to 1, relative to the heaviest running app.
    public let level: Double
    public let label: String

    public init(level: Double, label: String) {
        self.level = level
        self.label = label
    }
}

public func memoryDisplay(
    for app: AppMemory, heaviest: UInt64, installed: UInt64, style: MemoryLabel
) -> MemoryDisplay {
    let level = heaviest > 0 ? min(Double(app.bytes) / Double(heaviest), 1) : 0
    let text =
        switch style {
        case .amount: formatBytes(app.bytes)
        case .percent: "\(Int((Double(app.bytes) / Double(max(installed, 1)) * 100).rounded()))%"
        }
    return MemoryDisplay(level: level, label: app.isApproximate ? "~" + text : text)
}

/// "3.6 GB" or "820 MB", counting 1,024 the way Activity Monitor does.
public func formatBytes(_ bytes: UInt64) -> String {
    let megabytes = Double(bytes) / 1_048_576
    if megabytes.rounded() < 1000 { return "\(Int(megabytes.rounded())) MB" }
    return String(format: "%.1f GB", megabytes / 1024)
}
