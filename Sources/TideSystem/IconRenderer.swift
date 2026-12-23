import AppKit
import CoreImage.CIFilterBuiltins
import TideCore

/// Draws an icon once in its final style. The Dock keeps the result, so nothing here runs per frame.
public struct IconRenderer: Sendable {
    /// Sharp at the largest icon size and magnification on a Retina display.
    public static let pixels = 320
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let context = CIContext(options: [.workingColorSpace: space, .cacheIntermediates: false])
    private let storage: IconStorage

    public init(storage: IconStorage) {
        self.storage = storage
    }

    public func render(path: String, style: IconStyle) -> CGImage? {
        let base = style.imageFile.flatMap(storage.image).flatMap(Self.fitted) ?? Self.systemIcon(path)
        guard let base, style.changesPixels else { return base }
        return Self.styled(base, style)
    }

    /// Applies a style to a picture Tide drew itself.
    public static func restyled(_ image: CGImage, _ style: IconStyle) -> CGImage? {
        style.changesPixels ? styled(image, style) : image
    }

    public static func systemIcon(_ path: String) -> CGImage? {
        fitted(NSWorkspace.shared.icon(forFile: path))
    }

    public static func fitted(_ image: NSImage) -> CGImage? {
        draw { rect in image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1) }
    }

    private static func fitted(_ image: CGImage) -> CGImage? {
        let scale = Double(pixels) / Double(max(image.width, image.height))
        let size = CGSize(width: Double(image.width) * scale, height: Double(image.height) * scale)
        let origin = CGPoint(x: (Double(pixels) - size.width) / 2, y: (Double(pixels) - size.height) / 2)
        return draw { _ in
            NSGraphicsContext.current?.cgContext.draw(image, in: CGRect(origin: origin, size: size))
        }
    }

    /// Runs AppKit drawing into an icon-sized image.
    public static func draw(_ body: (CGRect) -> Void) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        body(CGRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    static func styled(_ base: CGImage, _ style: IconStyle) -> CGImage? {
        let original = CIImage(cgImage: base)
        var image = original
        if style.saturation != 1 || style.brightness != 0 {
            let filter = CIFilter.colorControls()
            filter.inputImage = image
            filter.saturation = Float(style.saturation)
            filter.brightness = Float(style.brightness)
            filter.contrast = 1
            image = filter.outputImage ?? image
        }
        if let tint = style.tint {
            let filter = CIFilter.colorMonochrome()
            filter.inputImage = image
            filter.color = color(tint)
            filter.intensity = Float(style.tintAmount)
            image = filter.outputImage ?? image
        }
        switch style.material {
        case .gold:
            image = lit(duotone(image, dark: 0x3A2204, light: 0xFFE08A, contrast: 1.25), strength: 0.42)
        case .brushedMetal:
            let metal = duotone(image, dark: 0x14181D, light: 0xAEB7C1, contrast: 1.3)
            image = lit(brushed(metal), strength: 0.34)
        case .glass:
            image = lit(faded(image, to: 0.82), strength: 0.5)
        case .neon:
            image = neon(image)
        case .wood:
            let wood = duotone(image, dark: 0x4A2510, light: 0xD9A066, contrast: 1.15)
            image = puffed(
                blended(CIFilter.softLightBlendMode(), grain(stretch: 9, contrast: 0.32), over: wood),
                depth: 5, light: 0.35)
        case .ice:
            let ice = duotone(image, dark: 0x1565A5, light: 0xD8F2FF, contrast: 1.2)
            let frosted = blended(CIFilter.softLightBlendMode(), grain(stretch: 6, contrast: 0.16), over: ice)
            image = lit(puffed(faded(frosted, to: 0.88), depth: 9, light: 0.95), strength: 0.45)
        case .holographic:
            let silver = duotone(image, dark: 0x3C3F5C, light: 0xFFFFFF, contrast: 1.2)
            image = lit(blended(CIFilter.multiplyBlendMode(), rainbow, over: silver), strength: 0.5)
        case .clay:
            image = clay(image)
        case nil: break
        }
        // Whatever the filters did, the icon keeps its own outline.
        let outline = CIFilter.sourceInCompositing()
        outline.inputImage = image
        outline.backgroundImage = original
        let extent = original.extent
        let finished = outline.outputImage.flatMap {
            context.createCGImage($0, from: extent, format: .RGBA8, colorSpace: space)
        }
        guard let art = style.art, let finished else { return finished }
        return ArtPainter.paint(finished, art)
    }

    private static func color(_ value: RGBA) -> CIColor {
        CIColor(red: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
    }

    /// Redraws the icon between two colours by lightness, which keeps its shape readable.
    private static func duotone(_ image: CIImage, dark: UInt32, light: UInt32, contrast: Float) -> CIImage {
        let grey = CIFilter.colorControls()
        grey.inputImage = image
        grey.saturation = 0
        grey.contrast = contrast
        let filter = CIFilter.falseColor()
        filter.inputImage = grey.outputImage
        filter.color0 = color(RGBA(hex: dark))
        filter.color1 = color(RGBA(hex: light))
        return filter.outputImage ?? image
    }

    /// A soft highlight from above and shade below, as if lit from the top.
    private static func lit(_ image: CIImage, strength: Double) -> CIImage {
        let height = image.extent.height
        let gradient = CIFilter.smoothLinearGradient()
        gradient.point0 = CGPoint(x: 0, y: height)
        gradient.point1 = CGPoint(x: height * 0.25, y: height * 0.35)
        gradient.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: strength)
        gradient.color1 = CIColor(red: 1, green: 1, blue: 1, alpha: 0)
        let over = CIFilter.sourceOverCompositing()
        over.inputImage = gradient.outputImage?.cropped(to: image.extent)
        over.backgroundImage = image
        return over.outputImage ?? image
    }

    private static func faded(_ image: CIImage, to alpha: Double) -> CIImage {
        let filter = CIFilter.colorMatrix()
        filter.inputImage = image
        filter.aVector = CIVector(x: 0, y: 0, z: 0, w: alpha)
        return filter.outputImage ?? image
    }

    private static func brushed(_ image: CIImage) -> CIImage {
        let blur = CIFilter.motionBlur()
        blur.inputImage = CIFilter.randomGenerator().outputImage
        blur.radius = 26
        blur.angle = 0
        let grain = CIFilter.colorControls()
        grain.inputImage = blur.outputImage?.cropped(to: image.extent)
        grain.saturation = 0
        grain.contrast = 2.6
        let blend = CIFilter.softLightBlendMode()
        blend.inputImage = grain.outputImage
        blend.backgroundImage = image
        return blend.outputImage?.cropped(to: image.extent) ?? image
    }

    /// Bright lines in the icon's own colours over a nearly black version of it.
    private static func neon(_ image: CIImage) -> CIImage {
        let dark = scaled(image, by: 0.2)
        let edges = CIFilter.edges()
        edges.inputImage = image
        edges.intensity = 7
        let mask = CIFilter.colorControls()
        let thick = CIFilter.morphologyMaximum()
        thick.inputImage = edges.outputImage
        thick.radius = 1.4
        mask.inputImage = thick.outputImage
        mask.saturation = 0
        mask.brightness = 0.05
        mask.contrast = 1.8
        let vivid = CIFilter.colorControls()
        vivid.inputImage = image
        vivid.saturation = 2
        vivid.brightness = 0.22
        let lines = CIFilter.multiplyBlendMode()
        lines.inputImage = mask.outputImage
        lines.backgroundImage = vivid.outputImage
        let glow = CIFilter.bloom()
        glow.inputImage = lines.outputImage?.cropped(to: image.extent)
        glow.radius = 12
        glow.intensity = 1.6
        let add = CIFilter.additionCompositing()
        add.inputImage = glow.outputImage?.cropped(to: image.extent)
        add.backgroundImage = dark
        return add.outputImage ?? image
    }

    /// Streaks along the icon. A higher stretch gives longer, smoother grain.
    private static func grain(stretch: Double, contrast: Float) -> CIImage {
        let grain = CIFilter.colorControls()
        grain.inputImage = CIFilter.randomGenerator().outputImage?
            .transformed(by: CGAffineTransform(rotationAngle: 0.12).scaledBy(x: stretch * 5, y: stretch / 2))
        grain.saturation = 0
        grain.contrast = contrast
        let solid = CIFilter.colorMatrix()
        solid.inputImage = grain.outputImage
        solid.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        solid.biasVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        return solid.outputImage ?? CIImage.empty()
    }

    private static let rainbow: CIImage = {
        let colors = [0xFF9ECF, 0xFFD48A, 0xB8FFB0, 0x8AE9FF, 0xB9A2FF, 0xFF9ECF, 0xFFE08A, 0x9CFFD9].map {
            RGBA(hex: $0)
        }
        let image = draw { rect in
            let gradient = NSGradient(
                colors: colors.map {
                    NSColor(srgbRed: $0.red, green: $0.green, blue: $0.blue, alpha: 1)
                })
            gradient?.draw(in: rect, angle: 52)
        }
        return image.map { CIImage(cgImage: $0) } ?? CIImage.empty()
    }()

    private static func blended(_ filter: CIFilter & CICompositeOperation, _ top: CIImage, over base: CIImage)
        -> CIImage
    {
        filter.inputImage = top.cropped(to: base.extent)
        filter.backgroundImage = base
        return filter.outputImage?.cropped(to: base.extent) ?? base
    }

    /// Soft shapes in gentle colours, like something pressed from modelling clay.
    private static func clay(_ image: CIImage) -> CIImage {
        let soft = CIFilter.median()
        soft.inputImage = image.clampedToExtent().applyingGaussianBlur(sigma: 1.6)
        let pastel = CIFilter.colorControls()
        pastel.inputImage = soft.outputImage?.cropped(to: image.extent)
        pastel.saturation = 0.82
        pastel.brightness = 0.04
        pastel.contrast = 0.86
        return puffed(pastel.outputImage ?? image, depth: 16, light: 0.6)
    }

    /// Rounds the edges: light along the top left, shade along the bottom right.
    private static func puffed(_ image: CIImage, depth: Double, light: Double) -> CIImage {
        func rim(_ x: Double, _ y: Double, _ shade: Double, _ alpha: Double) -> CIImage? {
            let inverse = CIFilter.colorMatrix()
            inverse.inputImage = image.composited(
                over: CIImage(color: .clear).cropped(to: image.extent.insetBy(dx: -90, dy: -90))
            )
            .transformed(by: CGAffineTransform(translationX: x * depth, y: y * depth))
            .applyingGaussianBlur(sigma: depth * 0.8)
            inverse.rVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            inverse.gVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            inverse.bVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            inverse.aVector = CIVector(x: 0, y: 0, z: 0, w: -alpha)
            inverse.biasVector = CIVector(x: shade, y: shade, z: shade, w: alpha)
            return inverse.outputImage?.cropped(to: image.extent)
        }
        let shaded = rim(-0.7, 0.9, 0, 0.55)?.composited(over: image) ?? image
        return rim(0.7, -0.9, 1, light)?.composited(over: shaded) ?? shaded
    }

    private static func scaled(_ image: CIImage, by amount: Double) -> CIImage {
        let filter = CIFilter.colorMatrix()
        filter.inputImage = image
        filter.rVector = CIVector(x: amount, y: 0, z: 0, w: 0)
        filter.gVector = CIVector(x: 0, y: amount, z: 0, w: 0)
        filter.bVector = CIVector(x: 0, y: 0, z: amount, w: 0)
        return filter.outputImage ?? image
    }
}
