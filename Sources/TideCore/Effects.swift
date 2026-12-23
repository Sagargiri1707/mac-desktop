import Foundation

// MARK: Heat

/// How far past the user's own memory limit an app is. Below the limit an app has no heat at all.
public enum Heat: Int, Comparable, CaseIterable, Sendable {
    case hot, burning

    /// Where the stage starts, as a multiple of the limit.
    var start: Double {
        switch self {
        case .hot: 1
        case .burning: 2
        }
    }

    public var face: String {
        switch self {
        case .hot: "🥵"
        case .burning: "🔥"
        }
    }

    public static func < (a: Heat, b: Heat) -> Bool { a.rawValue < b.rawValue }
}

/// Decides how hot each app is. An app near a boundary does not flicker: once it reaches a stage, it stays
/// there until it drops a little below.
public struct HeatTracker: Equatable, Sendable {
    private static let slack = 0.9
    public private(set) var stages: [Int32: Heat] = [:]

    public init() {}

    /// Apps at or over the limit.
    public var heavy: Set<Int32> { Set(stages.filter { $0.value >= .hot }.keys) }

    public mutating func update(_ apps: [Int32: AppMemory], installed: UInt64, limit: Double) {
        let old = stages
        stages = apps.values.reduce(into: [:]) { result, app in
            let share = Double(app.bytes) / (Double(installed) * limit)
            result[app.pid] = Heat.allCases.last { stage in
                let isReached = old[app.pid].map { $0 >= stage } ?? false
                return share >= stage.start * (isReached ? Self.slack : 1)
            }
        }
    }
}

// MARK: Sleepy apps

/// Remembers when each app was last in front.
public struct LastUsed: Equatable, Sendable {
    private var times: [String: Double] = [:]

    public init() {}

    public mutating func used(_ bundleID: String, at time: Double) { times[bundleID] = time }

    /// Apps left alone for at least `seconds`. An app not seen before starts counting now.
    public mutating func asleep(among apps: Set<String>, after seconds: Double, at time: Double) -> Set<
        String
    > {
        times = times.filter { apps.contains($0.key) }
        for app in apps where times[app] == nil { times[app] = time }
        return apps.filter { time - (times[$0] ?? time) >= seconds }
    }
}

// MARK: Unread

/// Whether a new badge means something arrived, rather than something was read.
public func isMoreUnread(_ new: String?, than old: String?) -> Bool {
    guard let new else { return false }
    guard let old else { return true }
    guard let new = Int(new), let old = Int(old) else { return false }
    return new > old
}

// MARK: Night

/// Whether the sun is below the horizon.
public func isNight(at date: Date, latitude: Double, longitude: Double) -> Bool {
    let radians = Double.pi / 180
    let days = date.timeIntervalSince1970 / 86_400 - 10_957.5
    let anomaly = (357.529 + 0.985_600_28 * days) * radians
    let meanLongitude = 280.459 + 0.985_647_36 * days
    let sun = (meanLongitude + 1.915 * sin(anomaly) + 0.02 * sin(2 * anomaly)) * radians
    let tilt = 23.439 * radians
    let declination = asin(sin(tilt) * sin(sun))
    let rightAscension = atan2(cos(tilt) * sin(sun), cos(sun)) / radians
    let sidereal = 280.460_618 + 360.985_647_37 * days
    let hourAngle = (sidereal + longitude - rightAscension) * radians
    let height = asin(
        sin(latitude * radians) * sin(declination)
            + cos(latitude * radians) * cos(declination) * cos(hourAngle))
    // The air bends light, so the sun still shows when it is just below the horizon.
    return height / radians < -0.833
}

/// Without a place to look up the sun, seven to seven stands in for the day.
public func isNight(at date: Date, city: City?, calendar: Calendar = .current) -> Bool {
    if let city { return isNight(at: date, latitude: city.latitude, longitude: city.longitude) }
    return !(7..<19).contains(calendar.component(.hour, from: date))
}

// MARK: Colour of a picture

/// The strongest colour in a picture, bright enough to glow. Nil when the picture is grey.
public func accentColor(in pixels: [RGBA]) -> RGBA? {
    var buckets = [(weight: Double, red: Double, green: Double, blue: Double)](
        repeating: (0, 0, 0, 0), count: 12)
    for pixel in pixels {
        let high = max(pixel.red, pixel.green, pixel.blue)
        let spread = high - min(pixel.red, pixel.green, pixel.blue)
        guard spread > 0.12 else { continue }
        let sector =
            if high == pixel.red {
                (pixel.green - pixel.blue) / spread
            } else if high == pixel.green {
                2 + (pixel.blue - pixel.red) / spread
            } else {
                4 + (pixel.red - pixel.green) / spread
            }
        let index = (Int((sector * 2).rounded()) + 12) % 12
        let weight = spread * pixel.alpha
        buckets[index].weight += weight
        buckets[index].red += pixel.red * weight
        buckets[index].green += pixel.green * weight
        buckets[index].blue += pixel.blue * weight
    }
    guard let best = buckets.max(by: { $0.weight < $1.weight }), best.weight > 0.02 * Double(pixels.count)
    else { return nil }
    let color = (best.red / best.weight, best.green / best.weight, best.blue / best.weight)
    let lift = max(1, 0.85 / max(color.0, color.1, color.2))
    return RGBA(color.0 * lift, color.1 * lift, color.2 * lift)
}
