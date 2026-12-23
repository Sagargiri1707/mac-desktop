import Foundation

public enum Material: String, Codable, CaseIterable, Sendable {
    case glass, gold, brushedMetal, neon, wood, ice, holographic, clay

    public var name: String {
        switch self {
        case .glass: "Glass"
        case .gold: "Gold"
        case .brushedMetal: "Brushed Metal"
        case .neon: "Neon"
        case .wood: "Wood"
        case .ice: "Ice"
        case .holographic: "Holographic"
        case .clay: "Clay"
        }
    }
}

/// Redraws the whole icon by hand, instead of changing what it is made of.
public enum ArtStyle: String, Codable, CaseIterable, Sendable {
    case watercolour, storybook, pencil, pixel

    public var name: String {
        switch self {
        case .watercolour: "Watercolour"
        case .storybook: "Storybook"
        case .pencil: "Pencil"
        case .pixel: "Pixel"
        }
    }
}

/// How one app's icon is drawn. The default changes nothing.
public struct IconStyle: Codable, Equatable, Hashable, Sendable {
    /// File name inside Tide's own Icons folder.
    public var imageFile: String?
    public var tint: RGBA?
    public var tintAmount = 0.5
    public var saturation = 1.0
    public var brightness = 0.0
    public var material: Material?
    public var art: ArtStyle?
    /// Shows the untouched macOS icon, ignoring the theme.
    public var keepsOriginal = false

    public init() {}

    public var changesPixels: Bool {
        tint != nil || saturation != 1 || brightness != 0 || material != nil || art != nil
    }

    /// The app's own style wins, then the art style of the whole Dock, then the theme's material.
    public static func resolved(custom: IconStyle?, dockArt: ArtStyle? = nil, themeMaterial: Material?)
        -> IconStyle
    {
        if let custom { return custom.keepsOriginal ? IconStyle() : custom }
        var style = IconStyle()
        style.art = dockArt
        // Gold or neon under a painting only muddies it.
        style.material = dockArt == nil ? themeMaterial : nil
        return style
    }
}
