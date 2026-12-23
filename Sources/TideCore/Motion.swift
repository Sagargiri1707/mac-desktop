import Foundation

/// A value that eases towards a target without overshooting. Exact for any frame length, so motion looks
/// the same at 60 and 120 frames per second.
public struct Spring: Equatable, Sendable {
    public var value: Double
    public var target: Double
    public private(set) var velocity = 0.0
    /// Higher is quicker.
    public var speed: Double

    public init(_ value: Double, speed: Double = 22) {
        self.value = value
        target = value
        self.speed = speed
    }

    public var isSettled: Bool { value == target && velocity == 0 }

    public mutating func jump(to newValue: Double) {
        value = newValue
        target = newValue
        velocity = 0
    }

    public mutating func step(_ seconds: Double) {
        let offset = value - target
        let push = velocity + speed * offset
        let decay = exp(-speed * seconds)
        value = target + (offset + push * seconds) * decay
        velocity = (velocity - speed * push * seconds) * decay
        if abs(value - target) < 0.002 && abs(velocity) < 0.02 { jump(to: target) }
    }
}

/// Maps positions along the resting Dock to positions along the magnified one.
///
/// The map is continuous and keeps the point under the pointer still, so icons glide rather than jump.
public struct Magnifier: Equatable, Sendable {
    public var pointer: Double
    public var radius: Double
    /// Extra size at the pointer: 0.5 means icons grow to 1.5 times.
    public var boost: Double

    public init(pointer: Double, radius: Double, boost: Double) {
        self.pointer = pointer
        self.radius = radius
        self.boost = boost
    }

    public func scale(at rest: Double) -> Double {
        let distance = abs(rest - pointer)
        guard distance < radius else { return 1 }
        let wave = cos(.pi * distance / (2 * radius))
        return 1 + boost * wave * wave
    }

    public func position(of rest: Double) -> Double {
        let distance = min(abs(rest - pointer), radius)
        let growth = boost * (distance / 2 + radius / (2 * .pi) * sin(.pi * distance / radius))
        return rest + (rest < pointer ? -growth : growth)
    }
}

/// Largest icon size, up to `wanted`, at which the magnified Dock still fits.
public func fittingIconSize(wanted: Double, units: Double, magnification: Double, available: Double) -> Double
{
    let growth = (magnification - 1) * magnificationRadius(iconSize: 1)
    return min(wanted, max(available / (units + growth + 0.5), 16))
}

public func magnificationRadius(iconSize: Double) -> Double { iconSize * 2.6 }

/// How far above the screen's bottom edge the Dock starts.
///
/// - Parameter reserved: space macOS keeps free at the bottom. It can stay reserved after Apple's Dock is
///   hidden, so it only counts while that Dock is showing. A few points are left even for a hidden one.
public func dockBottom(reserved: Double, replacesAppleDock: Bool) -> Double {
    replacesAppleDock || reserved <= 12 ? 0 : reserved
}
