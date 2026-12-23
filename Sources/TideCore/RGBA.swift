import Foundation

/// A colour that can be saved, compared and checked for contrast.
public struct RGBA: Codable, Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public init(hex: UInt32, alpha: Double = 1) {
        self.init(
            Double(hex >> 16 & 0xFF) / 255, Double(hex >> 8 & 0xFF) / 255, Double(hex & 0xFF) / 255, alpha)
    }

    public static let layoutColors: [RGBA] = [
        RGBA(hex: 0x3B82C4), RGBA(hex: 0xD9822B), RGBA(hex: 0x3E9B6B), RGBA(hex: 0xC24A5A),
        RGBA(hex: 0x7C6BC4), RGBA(hex: 0x7A828C),
    ]

    /// This colour drawn on top of an opaque one.
    public func over(_ base: RGBA) -> RGBA {
        func mix(_ top: Double, _ bottom: Double) -> Double { top * alpha + bottom * (1 - alpha) }
        return RGBA(mix(red, base.red), mix(green, base.green), mix(blue, base.blue))
    }

    /// WCAG contrast ratio between two opaque colours, from 1 to 21.
    public func contrast(with other: RGBA) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
