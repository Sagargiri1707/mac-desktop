import CoreGraphics
import Foundation
import TideCore

func paint(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    let color = RGBA(hex: hex)
    return CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: alpha)
}

/// Small things that both the icons and the Dock are decorated with.
extension CGContext {
    func disc(_ x: Double, _ y: Double, _ radius: Double, _ color: CGColor) {
        setFillColor(color)
        fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    func flower(_ x: Double, _ y: Double, _ radius: Double, petals: Int, petal: CGColor, middle: CGColor) {
        for index in 0..<petals {
            saveGState()
            translateBy(x: x, y: y)
            rotate(by: Double(index) / Double(petals) * 2 * .pi)
            setFillColor(petal)
            let width = radius * min(2.6 / Double(petals) * 1.5, 0.9)
            fillEllipse(in: CGRect(x: -width / 2, y: radius * 0.12, width: width, height: radius * 0.9))
            restoreGState()
        }
        disc(x, y, radius * 0.32, middle)
    }

    /// A five-pointed leaf with a stalk.
    func leaf(_ x: Double, _ y: Double, _ radius: Double, turn: Double, _ color: CGColor) {
        saveGState()
        translateBy(x: x, y: y)
        rotate(by: turn)
        let reach = [1.0, 0.45, 0.86, 0.38, 0.62, 0.3, 0.62, 0.38, 0.86, 0.45]
        let angles = [0, 0.3, 0.95, 1.35, 1.95, .pi, -1.95, -1.35, -0.95, -0.3]
        let points = zip(angles, reach).map { angle, part in
            CGPoint(x: sin(angle) * radius * part, y: cos(angle) * radius * part)
        }
        addLines(between: points)
        closePath()
        setFillColor(color)
        fillPath()
        setStrokeColor(paint(0x5A2A12, 0.55))
        setLineWidth(radius * 0.08)
        move(to: CGPoint(x: 0, y: radius * 0.7))
        addLine(to: CGPoint(x: 0, y: -radius * 0.85))
        strokePath()
        restoreGState()
    }

    func pine(_ x: Double, _ y: Double, tall: Double, _ color: CGColor, snowy: Bool = false) {
        setFillColor(paint(0x4A3223))
        fill(CGRect(x: x - tall * 0.04, y: y, width: tall * 0.08, height: tall * 0.2))
        for tier in 0..<3 {
            let base = y + tall * (0.14 + 0.24 * Double(tier))
            let half = tall * (0.3 - 0.07 * Double(tier))
            let top = base + tall * 0.38
            addLines(between: [
                CGPoint(x: x - half, y: base), CGPoint(x: x + half, y: base), CGPoint(x: x, y: top),
            ])
            closePath()
            setFillColor(color)
            fillPath()
            guard snowy else { continue }
            addLines(between: [
                CGPoint(x: x - half * 0.36, y: top - tall * 0.15), CGPoint(x: x, y: top - tall * 0.2),
                CGPoint(x: x + half * 0.36, y: top - tall * 0.15), CGPoint(x: x, y: top),
            ])
            closePath()
            setFillColor(paint(0xF7FBFF))
            fillPath()
        }
    }

    func starfish(_ x: Double, _ y: Double, _ radius: Double, turn: Double) {
        let points = (0..<10).map { index in
            let angle = turn + Double(index) * .pi / 5
            let reach = index.isMultiple(of: 2) ? radius : radius * 0.44
            return CGPoint(x: x + sin(angle) * reach, y: y + cos(angle) * reach)
        }
        addLines(between: points)
        closePath()
        setFillColor(paint(0xF0714A))
        setStrokeColor(paint(0xF0714A))
        setLineJoin(.round)
        setLineWidth(radius * 0.22)
        drawPath(using: .fillStroke)
        for index in 0..<5 {
            let angle = turn + Double(index) * 2 * .pi / 5
            disc(x + sin(angle) * radius * 0.5, y + cos(angle) * radius * 0.5, radius * 0.08, paint(0xFFD9B8))
        }
    }
}

/// The strip of scenery along the bottom of the Dock. One picture spans the screen.
public struct VibeScene {
    public static func image(_ vibe: Vibe, size: CGSize, scale: Double = 2) -> CGImage? {
        guard size.width >= 1, size.height >= 1,
            let context = CGContext(
                data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        var scene = VibeScene(context: context, width: size.width, height: size.height)
        scene.paintAll(vibe)
        return context.makeImage()
    }

    public static func leaf(in context: CGContext, radius: Double, color: RGBA) {
        context.leaf(
            0, 0, radius, turn: 0,
            CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha))
    }

    private let context: CGContext
    private let width: Double
    private let height: Double
    private var seed: UInt64 = 0x51_7C_C1_B7_27_22_0A_95

    private init(context: CGContext, width: Double, height: Double) {
        self.context = context
        self.width = width
        self.height = height
    }

    private mutating func random(_ range: ClosedRange<Double>) -> Double {
        seed ^= seed << 13
        seed ^= seed >> 7
        seed ^= seed << 17
        return range.lowerBound + Double(seed % 10_000) / 10_000 * (range.upperBound - range.lowerBound)
    }

    /// Ground with a soft rolling top, from the bottom edge up.
    private func hill(_ level: Double, sway: Double, wave: Double, shift: Double, _ color: CGColor) {
        let path = CGMutablePath()
        path.move(to: .zero)
        for x in stride(from: 0, through: width + 3, by: 3) {
            let turn = x / height / wave * 2 * .pi + shift
            path.addLine(
                to: CGPoint(x: x, y: height * (level + sway * sin(turn) + sway * 0.4 * sin(turn * 2.3))))
        }
        path.addLine(to: CGPoint(x: width + 3, y: 0))
        path.closeSubpath()
        context.addPath(path)
        context.setFillColor(color)
        context.fillPath()
    }

    private mutating func grass(_ colors: [UInt32], tall: Double) {
        context.setLineCap(.round)
        context.setLineWidth(1.3)
        var x = 0.0
        while x < width {
            context.setStrokeColor(paint(colors[Int(random(0...Double(colors.count) - 0.01))]))
            context.move(to: CGPoint(x: x, y: 0))
            let lean = random(-0.08...0.08) * height
            context.addQuadCurve(
                to: CGPoint(x: x + lean, y: height * tall * random(0.6...1.25)),
                control: CGPoint(x: x, y: height * tall * 0.6))
            context.strokePath()
            x += random(1...2.6)
        }
    }

    private mutating func paintAll(_ vibe: Vibe) {
        switch vibe {
        case .auto, .off: break
        case .snow:
            hill(0.3, sway: 0.05, wave: 4.3, shift: 1, paint(0xBCD4EA))
            var x = random(0...1) * height
            while x < width {
                context.pine(
                    x, height * 0.24, tall: height * random(0.34...0.6), paint(0x2F6B57), snowy: true)
                x += height * random(0.7...2.4)
            }
            hill(0.21, sway: 0.045, wave: 3.1, shift: 2.4, paint(0xF6FAFE))
        case .spring:
            hill(0.17, sway: 0.03, wave: 3.4, shift: 0, paint(0x5FAE57))
            grass([0x5FAE57, 0x7CC46A, 0x4A9A4C], tall: 0.28)
            let petals: [UInt32] = [0xFF9EC4, 0xFFFFFF, 0xC79BFF, 0xFFD25E]
            var x = 4.0
            while x < width {
                let radius = height * random(0.06...0.1)
                context.flower(
                    x, height * random(0.14...0.36), radius, petals: 5,
                    petal: paint(petals[Int(random(0...3.99))]), middle: paint(0xF6B93B))
                x += height * random(0.16...0.5)
            }
        case .summer:
            hill(0.16, sway: 0.03, wave: 4, shift: 1, paint(0x4F9A3E))
            grass([0x4F9A3E, 0x6DB34B, 0x8BC34A], tall: 0.24)
            var x = height * 0.3
            while x < width {
                let top = height * random(0.36...0.62)
                context.setStrokeColor(paint(0x3F7F33))
                context.setLineWidth(2)
                context.move(to: CGPoint(x: x, y: 0))
                context.addLine(to: CGPoint(x: x, y: top))
                context.strokePath()
                context.flower(
                    x, top, height * random(0.13...0.18), petals: 13, petal: paint(0xFFC527),
                    middle: paint(0x6B3E1D))
                x += height * random(0.55...1.4)
            }
        case .autumn:
            hill(0.13, sway: 0.03, wave: 3, shift: 0, paint(0x9A4A1C))
            let colors: [UInt32] = [0xC8401F, 0xE67A1E, 0xF2B030, 0x9C2F1B, 0xB8651B]
            for _ in 0..<Int(width / height * 16) {
                let y = height * (0.02 + 0.3 * pow(random(0...1), 1.7))
                context.leaf(
                    random(0...width), y, height * random(0.09...0.15), turn: random(0...6.2),
                    paint(colors[Int(random(0...4.99))]))
            }
        case .mountains: mountains()
        case .beach: beach()
        }
    }

    private mutating func mountains() {
        for (level, rock, seen) in [(0.42, 0x8FA9C4 as UInt32, 0.75), (0.2, 0x56708F, 1)] {
            var x = -height * random(0...1)
            while x < width {
                let half = height * random(0.65...1.1)
                let top = height * (level + random(0.24...0.48))
                let peak = CGPoint(x: x + half, y: top)
                context.addLines(between: [
                    CGPoint(x: x - half * 0.3, y: 0), peak, CGPoint(x: x + half * 2.3, y: 0),
                ])
                context.closePath()
                context.setFillColor(paint(rock, seen))
                context.fillPath()
                // Snow follows both slopes, with a ragged lower edge.
                let drop = height * 0.17
                func slope(_ side: Double, _ down: Double) -> CGPoint {
                    CGPoint(x: peak.x + side * half * 1.3 * down / top, y: top - down)
                }
                context.addLines(between: [
                    peak, slope(-1, drop), slope(-0.45, drop * 0.7), slope(-0.1, drop * 1.15),
                    slope(0.4, drop * 0.72), slope(1, drop),
                ])
                context.closePath()
                context.setFillColor(paint(0xF7FBFF, seen))
                context.fillPath()
                x += half * random(1.2...1.8)
            }
        }
        var x = 0.0
        while x < width {
            context.pine(x, -height * 0.03, tall: height * random(0.2...0.36), paint(0x23513F))
            x += height * random(0.1...0.34)
        }
    }

    private mutating func beach() {
        hill(0.42, sway: 0.012, wave: 1.3, shift: 0, paint(0x1E88B5))
        hill(0.35, sway: 0.016, wave: 1.7, shift: 2, paint(0x35AFCF))
        hill(0.27, sway: 0.03, wave: 2.6, shift: 1, paint(0xE9FBFF))
        hill(0.235, sway: 0.03, wave: 2.6, shift: 1, paint(0xF1D9A0))
        for _ in 0..<Int(width / 3) {
            context.disc(random(0...width), random(0...0.18) * height, 0.6, paint(0xC9A766))
        }
        let shades: [UInt32] = [0xE8443A, 0xF2A32C, 0x2D9C8F]
        var x = random(0.3...1) * height
        var turn = 0
        while x < width {
            if turn.isMultiple(of: 2) {
                let (foot, top, reach) = (height * 0.12, height * 0.66, height * 0.34)
                context.setStrokeColor(paint(0xFFFFFF))
                context.setLineWidth(1.6)
                context.move(to: CGPoint(x: x, y: foot))
                context.addLine(to: CGPoint(x: x, y: top))
                context.strokePath()
                for part in 0..<6 {
                    let start = Double.pi * Double(part) / 6
                    context.move(to: CGPoint(x: x, y: top - reach * 0.3))
                    context.addArc(
                        center: CGPoint(x: x, y: top - reach * 0.3), radius: reach, startAngle: start,
                        endAngle: start + .pi / 6, clockwise: false)
                    context.closePath()
                    context.setFillColor(
                        part.isMultiple(of: 2) ? paint(shades[turn / 2 % 3]) : paint(0xFFF7E8))
                    context.fillPath()
                }
            } else {
                context.starfish(x, height * 0.12, height * 0.065, turn: random(0...1))
            }
            x += height * random(0.7...1.6)
            turn += 1
        }
    }
}
