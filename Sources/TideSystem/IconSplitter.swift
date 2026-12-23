import CoreGraphics
import TideCore

/// An app's own icon, taken apart so its symbol can move over the empty tile.
public struct IconParts: Sendable {
    public let whole: CGImage
    public let plate: CGImage
    /// The symbol, or its pieces from back to front.
    public let pieces: [CGImage]
    /// What the symbol turns around, from 0 to 1, measured from the bottom left.
    public let center: CGPoint
}

extension IconRenderer {
    /// Nil when the background is too busy to rebuild behind the symbol. That icon simply stays still.
    public func split(path: String, style: IconStyle, motion: LivingIcon.Motion) -> IconParts? {
        Self.systemIcon(path).flatMap { Self.split($0, style: style, motion: motion) }
    }

    static func split(_ icon: CGImage, style: IconStyle, motion: LivingIcon.Motion) -> IconParts? {
        guard let source = pixels(of: icon) else { return nil }
        let side = Self.pixels
        // The symbol lives inside this square. Outside it, the tile's rim stays untouched.
        let margin = Int(Double(side) * 0.125)
        let area = margin..<(side - margin)
        func color(_ x: Int, _ y: Int) -> SIMD3<Float> {
            let i = (y * side + x) * 4
            return SIMD3(Float(source[i]), Float(source[i + 1]), Float(source[i + 2])) / 255
        }
        func distance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
            let d = a - b
            return max(abs(d.x), abs(d.y), abs(d.z))
        }

        // Tiles are one colour or shade from top to bottom, so each row's colour is read beside the symbol.
        var plate = source
        var alpha = [Float](repeating: 0, count: side * side)
        var low = (x: side, y: side)
        var high = (x: 0, y: 0)
        var disagreement: Float = 0
        for y in area {
            // The rim is lighter, and corners cut in near the top and bottom, so start well inside the tile.
            guard let edge = (0..<side / 3).first(where: { source[(y * side + $0) * 4 + 3] == 255 })
            else { return nil }
            let start = max(margin, edge + side / 28)
            let columns = start..<(side - start)
            let left = color(start, y)
            let right = color(side - start - 1, y)
            disagreement += distance(left, right)
            for x in columns {
                let part = Float(x - start) / Float(columns.count - 1)
                let base = left + (right - left) * part
                let i = (y * side + x) * 4
                for channel in 0..<3 { plate[i + channel] = UInt8(max(0, min(base[channel] * 255, 255))) }
                plate[i + 3] = 255
                let amount = max(0, min((distance(color(x, y), base) - 0.03) / 0.15, 1))
                alpha[y * side + x] = amount * amount * (3 - 2 * amount)
                guard amount > 0.5 else { continue }
                low = (min(low.x, x), min(low.y, y))
                high = (max(high.x, x), max(high.y, y))
            }
        }
        let size = max(high.x - low.x, high.y - low.y)
        guard disagreement / Float(area.count) < 0.06, size > side / 5,
            source[(side / 2 * side + margin) * 4 + 3] == 255
        else { return nil }
        let middle = (x: Double(low.x + high.x) / 2, y: Double(low.y + high.y) / 2)

        let whole = restyled(icon, style) ?? icon
        // Art styles redraw shapes, so they must see each piece's own edge. The rest only change colours.
        let redraws = style.art != nil
        guard let plateImage = image(plate).flatMap({ restyled($0, style) }),
            let look = redraws ? source : pixels(of: whole)
        else { return nil }
        func piece(_ belongs: (Double, Double) -> Bool) -> CGImage? {
            var cut = [UInt8](repeating: 0, count: side * side * 4)
            for y in area {
                for x in area where belongs(Double(x), Double(y)) {
                    let i = y * side + x
                    for channel in 0..<4 {
                        cut[i * 4 + channel] = UInt8(Float(look[i * 4 + channel]) * alpha[i])
                    }
                }
            }
            return image(cut).flatMap { redraws ? restyled($0, style) : $0 }
        }
        let pieces: [CGImage?]
        switch motion {
        case .eye:
            // The white gap between the ring and the middle is a quarter of the way out.
            let edge = Double(size) * 0.245
            let isInside = { (x: Double, y: Double) in
                (x - middle.x) * (x - middle.x) + (y - middle.y) * (y - middle.y) < edge * edge
            }
            pieces = [piece { !isInside($0, $1) }, piece(isInside)]
        case .caret:
            // The cursor is whatever stands to the right of the widest empty column.
            let filled = area.map { x in area.contains { alpha[$0 * side + x] > 0.5 } }
            let gap = area.last { x in
                x > low.x && x < high.x && !filled[x - margin]
            }
            guard let gap else { return nil }
            pieces = [piece { x, _ in x <= Double(gap) }, piece { x, _ in x > Double(gap) }]
        default: pieces = [piece { _, _ in true }]
        }
        guard !pieces.contains(where: { $0 == nil }) else { return nil }
        return IconParts(
            whole: whole, plate: plateImage, pieces: pieces.compactMap { $0 },
            center: CGPoint(x: (middle.x + 0.5) / Double(side), y: 1 - (middle.y + 0.5) / Double(side)))
    }

    private static func canvas(_ data: UnsafeMutableRawPointer?) -> CGContext? {
        CGContext(
            data: data, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Rows run from top to bottom.
    private static func pixels(of image: CGImage) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: pixels * pixels * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = canvas(buffer.baseAddress) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
            return true
        }
        return isDrawn ? bytes : nil
    }

    private static func image(_ bytes: [UInt8]) -> CGImage? {
        var bytes = bytes
        return bytes.withUnsafeMutableBytes { canvas($0.baseAddress)?.makeImage() }
    }
}
