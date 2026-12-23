import CoreGraphics
import Foundation
import TideCore

/// Redraws a finished icon by hand: watercolour, storybook, pencil or pixels.
///
/// Works on plain pixels, once per icon, away from the main thread. Nothing here runs per frame.
struct ArtPainter {
    private typealias Pixel = SIMD4<Float>

    private let width: Int
    private let height: Int
    /// Straight colour in the first three parts, coverage in the fourth.
    private var pixels: [Pixel]

    static func paint(_ image: CGImage, _ art: ArtStyle) -> CGImage? {
        guard var painter = ArtPainter(image) else { return nil }
        switch art {
        case .watercolour: painter.watercolour()
        case .storybook: painter.storybook()
        case .pencil: painter.pencil()
        case .pixel: painter.pixelate()
        }
        return painter.image()
    }

    private static let info = CGImageAlphaInfo.premultipliedLast.rawValue
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    private init?(_ image: CGImage) {
        width = image.width
        height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard
            let context = CGContext(
                data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: Self.space, bitmapInfo: Self.info)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        pixels = (0..<width * height).map { index in
            let at = index * 4
            let alpha = Float(bytes[at + 3]) / 255
            guard alpha > 0 else { return Pixel(0, 0, 0, 0) }
            let scale = 1 / (255 * alpha)
            return Pixel(
                Float(bytes[at]) * scale, Float(bytes[at + 1]) * scale, Float(bytes[at + 2]) * scale, alpha)
        }
        solidify()
    }

    private func image() -> CGImage? {
        var bytes = [UInt8](repeating: 0, count: pixels.count * 4)
        for (index, pixel) in pixels.enumerated() {
            let clean = pixel.clamped(lowerBound: .zero, upperBound: .one)
            for part in 0..<3 { bytes[index * 4 + part] = UInt8(clean[part] * clean.w * 255) }
            bytes[index * 4 + 3] = UInt8(clean.w * 255)
        }
        return CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: Self.space, bitmapInfo: Self.info)?.makeImage()
    }

    // MARK: Styles

    private mutating func watercolour() {
        wobble(by: 17, scale: 0.024)
        smooth(radius: 7)
        let edges = edges(reach: 3)
        pixels = mapped { index, x, y, pixel in
            let edge = edges[index]
            let pigment = Self.clouds(x * 0.018, y * 0.018, 21)
            let grain = Self.noise(x * 0.56, y * 0.56, 5) - 0.5
            // Thin paint lets the paper through; it gathers and darkens where a wash stops.
            var strength: Float = 0.46 + pigment * 0.72
            strength += edge * 0.35 + grain * 0.12
            strength = min(1.08, strength)
            var result = Pixel.one - (Pixel.one - Self.vivid(pixel, 1.18)) * strength
            result -= Pixel(repeating: edge * 0.1)
            result.w = pixel.w
            return result
        }
    }

    private mutating func storybook() {
        paintScenery()
        wobble(by: 6, scale: 0.045)
        smooth(radius: 4)
        let edges = edges(reach: 1)
        pixels = mapped { index, x, y, pixel in
            let stroke = Self.clouds(x * 0.024 + y * 0.016, y * 0.072, 31) - 0.5
            let sunlight = max(0, 0.5 - y / Float(height)) * 0.22
            var result = Self.vivid(pixel, 1.06) * Pixel(1.02, 1, 0.95, 1)
            let warmth = Pixel(1, 0.9, 0.65, 0) * sunlight
            result += Pixel(repeating: stroke * 0.14) + warmth
            result *= 1 - edges[index] * 0.5
            result.w = pixel.w
            return result
        }
    }

    private mutating func pencil() {
        wobble(by: 7, scale: 0.04)
        smooth(radius: 3)
        let edges = edges(reach: 1)
        pixels = mapped { index, x, y, pixel in
            let light = Self.lightness(pixel)
            let grain = Self.noise(x * 0.48, y * 0.48, 8)
            let bend = Self.noise(x * 0.04, y * 0.04, 2) * 4
            let line: Float = sin((x + y) * 0.72 + bend) * 0.5 + 0.5
            let marks: Float = edges[index] * 1.8 + line * (1 - light) * 0.8
            let ink = min(1, marks * (0.65 + grain * 0.5))
            var result = Self.mix(Pixel(0.97, 0.95, 0.9, 1), Pixel(0.17, 0.17, 0.21, 1), ink)
            result = result * 0.72 + result * Self.vivid(pixel, 1.3) * 0.28
            result.w = pixel.w
            return result
        }
    }

    /// Big square blocks in few colours. Each block takes one colour, not an average, so it stays crisp.
    private mutating func pixelate() {
        smooth(radius: 3)
        let block = max(width / 26, 1)
        let source = pixels
        let offset = (width % block) / 2
        for y in 0..<height {
            for x in 0..<width {
                func middle(_ value: Int, _ count: Int) -> Int {
                    let cell = (value - offset + block) / block - 1
                    return min(max(cell * block + offset + block / 2, 0), count - 1)
                }
                let pixel = source[middle(y, height) * width + middle(x, width)]
                var result = Self.vivid(pixel, 1.25)
                result = (result * 5).rounded(.toNearestOrAwayFromZero) / 5
                result.w = pixel.w > 0.5 ? 1 : 0
                pixels[y * width + x] = result
            }
        }
    }

    // MARK: Scenery

    /// Turns a plain light background into a summer sky over hills, and a plain dark one into a starry night.
    private mutating func paintScenery() {
        for isNight in [false, true] {
            let mask = backdrop { pixel in
                let (low, high) = (pixel.darkest, pixel.brightest)
                return isNight ? high < 0.24 : low > 0.82 && high - low < 0.1
            }
            guard mask.reduce(0, +) > Float(width * height) * 0.12 else { continue }
            let soft = boxSums(mask.map { Pixel(repeating: $0) }).averages(radius: 1, width, height)
            pixels = mapped { index, x, y, pixel in
                let amount = soft[index].x
                guard amount > 0 else { return pixel }
                let u = x / Float(width)
                let v = y / Float(height)
                var scene = isNight ? Self.night(u, v) : Self.meadow(u, v)
                scene = pixel * (1 - amount) + scene * amount
                scene.w = pixel.w
                return scene
            }
        }
    }

    private static func meadow(_ u: Float, _ v: Float) -> Pixel {
        let far = 0.70 + 0.035 * sin(u * 9 + 0.6)
        let near = 0.78 + 0.045 * sin(u * 6 + 3.4)
        if v > near { return mix(Pixel(0.42, 0.72, 0.28, 1), Pixel(0.22, 0.52, 0.22, 1), (v - near) * 6) }
        if v > far { return mix(Pixel(0.62, 0.82, 0.48, 1), Pixel(0.45, 0.7, 0.4, 1), (v - far) * 9) }
        let sky = mix(Pixel(0.33, 0.66, 0.92, 1), Pixel(0.82, 0.94, 0.97, 1), v * 1.35)
        let puff = clouds(u * 5.5, v * 9, 44)
        let cloud = min(max((puff - 0.52) * 9, 0), 1)
        return mix(sky, Pixel(1, 0.99, 0.96, 1), cloud)
    }

    private static func night(_ u: Float, _ v: Float) -> Pixel {
        let hill = 0.77 + 0.04 * sin(u * 7 + 1)
        if v > hill { return Pixel(0.07, 0.13, 0.2, 1) }
        var sky = mix(Pixel(0.07, 0.09, 0.27, 1), Pixel(0.27, 0.27, 0.52, 1), v * 1.2)
        let cell = SIMD2(Int(u * 17), Int(v * 17))
        if random(cell.x, cell.y, 70) > 0.8 {
            let star = SIMD2(Float(cell.x) + 0.5, Float(cell.y) + 0.5) - SIMD2(u, v) * 17
            sky = mix(sky, Pixel(1, 0.96, 0.8, 1), max(0, 1 - (star * star).sum() * 14))
        }
        return sky
    }

    /// The plain area that reaches the icon's outline, as 0 or 1 for each pixel.
    private func backdrop(_ matches: (Pixel) -> Bool) -> [Float] {
        var mask = [Float](repeating: 0, count: pixels.count)
        var waiting: [Int] = []
        func visit(_ index: Int) {
            guard mask[index] == 0, pixels[index].w > 0.5, matches(pixels[index]) else { return }
            mask[index] = 1
            waiting.append(index)
        }
        // Skip a thin rim, because many icons have a light or dark line along their edge.
        let rim = max(width / 40, 1)
        for y in rim..<height - rim {
            for x in rim..<width - rim {
                let index = y * width + x
                guard pixels[index].w > 0.9 else { continue }
                let isNearOutline =
                    pixels[index - rim].w < 0.5 || pixels[index + rim].w < 0.5
                    || pixels[index - rim * width].w < 0.5 || pixels[index + rim * width].w < 0.5
                if isNearOutline { visit(index) }
            }
        }
        while let index = waiting.popLast() {
            let x = index % width
            if x > 0 { visit(index - 1) }
            if x < width - 1 { visit(index + 1) }
            if index >= width { visit(index - width) }
            if index < pixels.count - width { visit(index + width) }
        }
        return mask
    }

    // MARK: Tools

    /// Drops the soft shadow and carries colour a little past the outline, so moved edges stay clean.
    private mutating func solidify() {
        let solid = pixels.map { $0.w > 0.75 ? Pixel($0.x, $0.y, $0.z, 1) : .zero }
        let near = boxSums(solid).averages(radius: 14, width, height)
        for index in pixels.indices {
            let alpha = pixels[index].w
            if alpha <= 0.75 {
                let sum = near[index]
                pixels[index] = sum.w > 0 ? sum / sum.w : .one
            }
            pixels[index].w = min(max((alpha - 0.45) / 0.3, 0), 1)
        }
    }

    private func mapped(_ change: (Int, Float, Float, Pixel) -> Pixel) -> [Pixel] {
        pixels.indices.map { index in
            change(index, Float(index % width), Float(index / width), pixels[index])
        }
    }

    private mutating func wobble(by amount: Float, scale: Float) {
        let source = pixels
        pixels = mapped { _, x, y, _ in
            let dx = (Self.clouds(x * scale, y * scale, 3) - 0.5) * amount
            let dy = (Self.clouds(x * scale, y * scale, 9) - 0.5) * amount
            let u = min(max(x + dx, 0), Float(width - 1))
            let v = min(max(y + dy, 0), Float(height - 1))
            let (left, top) = (Int(u), Int(v))
            let (right, bottom) = (min(left + 1, width - 1), min(top + 1, height - 1))
            let above = Self.mix(source[top * width + left], source[top * width + right], u - Float(left))
            let below = Self.mix(
                source[bottom * width + left], source[bottom * width + right], u - Float(left))
            return Self.mix(above, below, v - Float(top))
        }
    }

    /// Flattens areas into brush strokes and keeps edges sharp: each pixel takes the calmest of its four
    /// neighbouring squares. Small details that would vanish are put back.
    private mutating func smooth(radius: Int) {
        let source = pixels
        let sums = boxSums(source)
        let squares = boxSums(source.map { $0 * $0 })
        for y in 0..<height {
            for x in 0..<width {
                var best = Float.infinity
                var calmest = Pixel.zero
                for (dx, dy) in [(-radius, -radius), (0, -radius), (-radius, 0), (0, 0)] {
                    let mean = sums.average(x + dx, y + dy, x + dx + radius, y + dy + radius, width, height)
                    let square = squares.average(
                        x + dx, y + dy, x + dx + radius, y + dy + radius, width, height)
                    let spread = (square - mean * mean).sum()
                    if spread < best { (best, calmest) = (spread, mean) }
                }
                let index = y * width + x
                let old = source[index]
                let lost = old - calmest
                let amount = min(max((abs(lost.x) + abs(lost.y) + abs(lost.z) - 0.35) * 2.2, 0), 1)
                calmest = Self.mix(calmest, old, amount)
                calmest.w = old.w
                pixels[index] = calmest
            }
        }
    }

    /// How sharply the picture changes at each pixel, the outline included, from 0 to 1.
    private func edges(reach: Int) -> [Float] {
        let flat = pixels.map { pixel in
            var result = pixel * pixel.w + Pixel.one * (1 - pixel.w)
            result.w = pixel.w * 0.5
            return result
        }
        return pixels.indices.map { index in
            let (x, y) = (index % width, index / width)
            let across =
                flat[y * width + min(x + reach, width - 1)] - flat[y * width + max(x - reach, 0)]
            let down =
                flat[min(y + reach, height - 1) * width + x] - flat[max(y - reach, 0) * width + x]
            return min(1, ((across * across).sum() + (down * down).sum()).squareRoot())
        }
    }

    /// Running totals, which make the average of any rectangle equally cheap.
    private struct BoxSums {
        var totals: [SIMD4<Double>]

        func average(
            _ left: Int, _ top: Int, _ right: Int, _ bottom: Int, _ width: Int, _ height: Int
        ) -> Pixel {
            let (x0, y0) = (min(max(left, 0), width - 1), min(max(top, 0), height - 1))
            let (x1, y1) = (min(max(right, 0), width - 1) + 1, min(max(bottom, 0), height - 1) + 1)
            let row = width + 1
            let sum =
                totals[y1 * row + x1] - totals[y0 * row + x1] - totals[y1 * row + x0]
                + totals[y0 * row + x0]
            return Pixel(sum / Double((x1 - x0) * (y1 - y0)))
        }

        func averages(radius: Int, _ width: Int, _ height: Int) -> [Pixel] {
            (0..<width * height).map { index in
                let (x, y) = (index % width, index / width)
                return average(x - radius, y - radius, x + radius, y + radius, width, height)
            }
        }
    }

    private func boxSums(_ values: [Pixel]) -> BoxSums {
        let row = width + 1
        var totals = [SIMD4<Double>](repeating: .zero, count: row * (height + 1))
        for y in 0..<height {
            var line = SIMD4<Double>.zero
            for x in 0..<width {
                line += SIMD4<Double>(values[y * width + x])
                totals[(y + 1) * row + x + 1] = totals[y * row + x + 1] + line
            }
        }
        return BoxSums(totals: totals)
    }

    private static func mix(_ a: Pixel, _ b: Pixel, _ amount: Float) -> Pixel {
        a + (b - a) * min(max(amount, 0), 1)
    }

    private static func lightness(_ pixel: Pixel) -> Float {
        pixel.x * 0.3 + pixel.y * 0.59 + pixel.z * 0.11
    }

    private static func vivid(_ pixel: Pixel, _ amount: Float) -> Pixel {
        let grey = Pixel(repeating: lightness(pixel))
        return grey + (pixel - grey) * amount
    }

    /// The same number every time for the same place, so an icon never changes between drawings.
    private static func random(_ x: Int, _ y: Int, _ seed: Int) -> Float {
        var hash = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 982_451_653)
        hash = (hash ^ (hash >> 13)) &* 1_274_126_177
        return Float((hash ^ (hash >> 16)) & 0xffff) / 65535
    }

    private static func noise(_ x: Float, _ y: Float, _ seed: Int) -> Float {
        let (left, top) = (Int(x.rounded(.down)), Int(y.rounded(.down)))
        var (u, v) = (x - Float(left), y - Float(top))
        u = u * u * (3 - 2 * u)
        v = v * v * (3 - 2 * v)
        let above = random(left, top, seed) * (1 - u) + random(left + 1, top, seed) * u
        let below = random(left, top + 1, seed) * (1 - u) + random(left + 1, top + 1, seed) * u
        return above * (1 - v) + below * v
    }

    private static func clouds(_ x: Float, _ y: Float, _ seed: Int) -> Float {
        noise(x, y, seed) * 0.55 + noise(x * 2.1, y * 2.1, seed + 1) * 0.3
            + noise(x * 4.3, y * 4.3, seed + 2) * 0.15
    }
}

extension SIMD4<Float> {
    fileprivate var darkest: Float { Swift.min(x, y, z) }
    fileprivate var brightest: Float { Swift.max(x, y, z) }
}
