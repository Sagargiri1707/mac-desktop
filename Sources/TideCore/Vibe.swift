import Foundation

/// Scenery laid over any theme: something on the icons, a strip along the Dock, and pieces that drift down.
public enum Vibe: String, Codable, CaseIterable, Sendable {
    /// Follows the seasons.
    case auto
    case off
    case snow, spring, summer, autumn, mountains, beach

    public var name: String {
        switch self {
        case .auto: "By season"
        case .off: "None"
        case .snow: "Snow"
        case .spring: "Spring"
        case .summer: "Summer"
        case .autumn: "Autumn"
        case .mountains: "Mountains"
        case .beach: "Beach"
        }
    }

    /// What to draw on a day. South of the equator the seasons are half a year apart.
    public func drawn(on date: Date, latitude: Double? = nil, calendar: Calendar = .current) -> Vibe? {
        switch self {
        case .off: return nil
        case .auto:
            var month = calendar.component(.month, from: date)
            if let latitude, latitude < 0 { month = (month + 5) % 12 + 1 }
            switch month {
            case 3...5: return .spring
            case 6...8: return .summer
            case 9...11: return .autumn
            default: return .snow
            }
        default: return self
        }
    }
}
