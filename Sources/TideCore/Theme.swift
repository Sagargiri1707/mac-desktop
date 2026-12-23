public enum ThemeID: String, Codable, CaseIterable, Sendable {
    case clear, sumi, mixtape, arcade, greenhouse, drive, terrazzo, blueprint, stargazer, velvet

    /// Settings saved with an older or unknown theme open with the nearest one instead of failing.
    public init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        let successors: [String: ThemeID] = [
            "graphite": .stargazer, "brass": .velvet, "voltage": .arcade, "paper": .sumi,
        ]
        self = ThemeID(rawValue: name) ?? successors[name] ?? .clear
    }
}

public enum Lettering: Sendable {
    case rounded, serif, typewriter
}

/// A ready-made look for the whole Dock. Each one also has a scene, painted by `ThemeScene`.
public struct Theme: Equatable, Sendable {
    public let id: ThemeID
    public let name: String
    public let mood: String
    /// Laid over the glass, under the scene. A low alpha lets the wallpaper through.
    public let background: RGBA
    public let edge: RGBA
    public let indicator: RGBA
    public let fill: RGBA
    public let labelText: RGBA
    public let labelBackground: RGBA
    public var material: Material?
    public var lettering = Lettering.rounded
    /// Corner radius as a share of the icon size.
    public var corner = 0.36

    /// The same in every theme, so a heavy app always reads as a warning.
    public static let warning = RGBA(hex: 0xFF6A3D)

    /// True when the Dock is light or see-through, which needs a darker backdrop in pictures.
    public var isLight: Bool {
        id == .clear || background.over(RGBA(0, 0, 0)).contrast(with: RGBA(0, 0, 0)) > 8
    }

    public static func named(_ id: ThemeID) -> Theme {
        switch id {
        case .clear:
            Theme(
                id: id, name: "Clear", mood: "Plain glass, nothing else",
                background: RGBA(1, 1, 1, 0.08), edge: RGBA(1, 1, 1, 0.35), indicator: RGBA(1, 1, 1, 0.95),
                fill: RGBA(hex: 0x2F9BFF), labelText: RGBA(1, 1, 1),
                labelBackground: RGBA(hex: 0x14202E, alpha: 0.9))
        case .sumi:
            Theme(
                id: id, name: "Ink Wash", mood: "Misty mountains on rice paper",
                background: RGBA(hex: 0xF1EADB, alpha: 0.95), edge: RGBA(hex: 0x2B2622, alpha: 0.35),
                indicator: RGBA(hex: 0xB3392F), fill: RGBA(hex: 0xB3392F), labelText: RGBA(hex: 0x2B2622),
                labelBackground: RGBA(hex: 0xFBF7EE, alpha: 0.95), lettering: .serif, corner: 0.18)
        case .mixtape:
            Theme(
                id: id, name: "Mixtape", mood: "Stripes from a 1980s cassette",
                background: RGBA(hex: 0xEFE3CB, alpha: 0.97), edge: RGBA(hex: 0x3B2A1E, alpha: 0.5),
                indicator: RGBA(hex: 0x3B2A1E), fill: RGBA(hex: 0xE0662A), labelText: RGBA(hex: 0x3B2A1E),
                labelBackground: RGBA(hex: 0xFFF8E8, alpha: 0.95), corner: 0.14)
        case .arcade:
            Theme(
                id: id, name: "Arcade", mood: "Pixel creatures under the stars",
                background: RGBA(hex: 0x0B0820, alpha: 0.95), edge: RGBA(hex: 0x39F0E6, alpha: 0.9),
                indicator: RGBA(hex: 0x39F0E6), fill: RGBA(hex: 0xFF4FA3), labelText: RGBA(hex: 0xFFE94A),
                labelBackground: RGBA(hex: 0x120C33, alpha: 0.95), material: .neon, lettering: .typewriter,
                corner: 0.06)
        case .greenhouse:
            Theme(
                id: id, name: "Greenhouse", mood: "Leaves pressed against the glass",
                background: RGBA(hex: 0x12291D, alpha: 0.86), edge: RGBA(hex: 0x9CCB8A, alpha: 0.5),
                indicator: RGBA(hex: 0xD6F0A8), fill: RGBA(hex: 0x8CCB5E), labelText: RGBA(hex: 0xEAF6DF),
                labelBackground: RGBA(hex: 0x0F2118, alpha: 0.94))
        case .drive:
            Theme(
                id: id, name: "Sunset Drive", mood: "Palms, haze and a low sun",
                background: RGBA(hex: 0x3B1458, alpha: 0.96), edge: RGBA(hex: 0xFFB057, alpha: 0.8),
                indicator: RGBA(hex: 0xFFE6D0), fill: RGBA(hex: 0xFF6FA0), labelText: RGBA(hex: 0xFFE6D0),
                labelBackground: RGBA(hex: 0x24103F, alpha: 0.94), material: .glass)
        case .terrazzo:
            Theme(
                id: id, name: "Terrazzo", mood: "Coloured stone chips, soft clay icons",
                background: RGBA(hex: 0xF4EFE8, alpha: 0.97), edge: RGBA(0, 0, 0, 0.12),
                indicator: RGBA(hex: 0x2E2A28), fill: RGBA(hex: 0xD9694A), labelText: RGBA(hex: 0x2E2A28),
                labelBackground: RGBA(hex: 0xFFFFFF, alpha: 0.95), material: .clay, corner: 0.6)
        case .blueprint:
            Theme(
                id: id, name: "Blueprint", mood: "An architect's drawing, drawn to scale",
                background: RGBA(hex: 0x1B4B8F, alpha: 0.95), edge: RGBA(1, 1, 1, 0.7),
                indicator: RGBA(1, 1, 1), fill: RGBA(hex: 0xFFD166), labelText: RGBA(1, 1, 1),
                labelBackground: RGBA(hex: 0x12386E, alpha: 0.95), lettering: .typewriter, corner: 0.04)
        case .stargazer:
            Theme(
                id: id, name: "Stargazer", mood: "Constellations traced in gold",
                background: RGBA(hex: 0x0C1533, alpha: 0.94), edge: RGBA(hex: 0xE2B75B, alpha: 0.6),
                indicator: RGBA(hex: 0xF3E3B3), fill: RGBA(hex: 0xE2B75B), labelText: RGBA(hex: 0xF3E3B3),
                labelBackground: RGBA(hex: 0x0A1129, alpha: 0.95), material: .holographic, lettering: .serif)
        case .velvet:
            Theme(
                id: id, name: "Velvet", mood: "Theatre curtains with gold trim",
                background: RGBA(hex: 0x5A0F1E, alpha: 0.97), edge: RGBA(hex: 0xE8B85C, alpha: 0.8),
                indicator: RGBA(hex: 0xFFE3B0), fill: RGBA(hex: 0xF0B04A), labelText: RGBA(hex: 0xFFE3B0),
                labelBackground: RGBA(hex: 0x3D0A14, alpha: 0.95), material: .gold, lettering: .serif,
                corner: 0.24)
        }
    }

    public static let all = ThemeID.allCases.map(named)
}
