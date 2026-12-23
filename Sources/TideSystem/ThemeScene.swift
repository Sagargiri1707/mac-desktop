import CoreGraphics
import Foundation
import TideCore

extension RGBA {
    fileprivate var cg: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}

/// Paints what each theme shows behind the icons. Clear has no picture. One picture spans the screen, so the boxes of a split Dock
/// look like windows onto the same place.
public struct ThemeScene {
    public static func image(_ id: ThemeID, size: CGSize, scale: Double = 2) -> CGImage? {
        guard id != .clear, size.width >= 1, size.height >= 1,
            let context = CGContext(
                data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        var scene = ThemeScene(context: context, width: size.width, height: size.height)
        scene.paint(id)
        return context.makeImage()
    }

    private let context: CGContext
    private let width: Double
    private let height: Double
    private var seed: UInt64 = 0x9E37_79B9_7F4A_7C15

    private init(context: CGContext, width: Double, height: Double) {
        self.context = context
        self.width = width
        self.height = height
    }

    private mutating func paint(_ id: ThemeID) {
        switch id {
        case .clear: break
        case .sumi: sumi()
        case .mixtape: mixtape()
        case .arcade: arcade()
        case .greenhouse: greenhouse()
        case .drive: drive()
        case .terrazzo: terrazzo()
        case .blueprint: blueprint()
        case .stargazer: stargazer()
        case .velvet: velvet()
        }
    }

    // MARK: Tools

    /// The same numbers every time, so a scene never changes between redraws.
    private mutating func random(_ range: ClosedRange<Double>) -> Double {
        seed ^= seed << 13
        seed ^= seed >> 7
        seed ^= seed << 17
        return range.lowerBound + Double(seed % 10_000) / 10_000 * (range.upperBound - range.lowerBound)
    }

    private func fill(_ rect: CGRect, _ color: RGBA) {
        context.setFillColor(color.cg)
        context.fill(rect)
    }

    private func circle(_ x: Double, _ y: Double, _ radius: Double, _ color: RGBA) {
        context.setFillColor(color.cg)
        context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private func gradient(_ colors: [RGBA], from start: CGPoint, to end: CGPoint) {
        let blend = CGGradient(colorsSpace: nil, colors: colors.map(\.cg) as CFArray, locations: nil)!
        context.drawLinearGradient(
            blend, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private func sky(_ colors: [RGBA]) {
        gradient(colors, from: .zero, to: CGPoint(x: 0, y: height))
    }

    // MARK: Scenes

    private mutating func sumi() {
        circle(width * 0.5 + height * 1.2, height * 0.66, height * 0.2, RGBA(hex: 0xC2402F, alpha: 0.85))
        for layer in 0..<3 {
            let depth = Double(layer)
            let base = height * (0.52 - depth * 0.16)
            let path = CGMutablePath()
            path.move(to: .zero)
            var x = -height
            path.addLine(to: CGPoint(x: x, y: base))
            while x < width + height {
                let step = random(0.6...1.5) * height
                let peak = base + random(0.1...0.42) * height
                path.addQuadCurve(
                    to: CGPoint(x: x + step / 2, y: peak),
                    control: CGPoint(x: x + step * 0.36, y: base + height * 0.04))
                path.addQuadCurve(
                    to: CGPoint(x: x + step, y: base),
                    control: CGPoint(x: x + step * 0.66, y: base + height * 0.06))
                x += step
            }
            path.addLine(to: CGPoint(x: x, y: 0))
            path.closeSubpath()
            context.saveGState()
            context.addPath(path)
            context.clip()
            // Ink is darkest at the ridge and thins into mist below it.
            let ink = 0.2 + depth * 0.17
            gradient(
                [RGBA(hex: 0x2B2F36, alpha: 0.02), RGBA(hex: 0x2B2F36, alpha: ink)],
                from: CGPoint(x: 0, y: base - height * 0.24), to: CGPoint(x: 0, y: base + height * 0.3))
            context.restoreGState()
        }
        for _ in 0..<Int(width / height / 2.4) {
            let (x, y) = (random(0...width), random(0.74...0.92) * height)
            context.setStrokeColor(RGBA(hex: 0x2B2622, alpha: 0.75).cg)
            context.setLineWidth(1)
            context.setLineCap(.round)
            let wing = height * 0.06
            context.move(to: CGPoint(x: x - wing, y: y + wing * 0.5))
            context.addQuadCurve(
                to: CGPoint(x: x, y: y), control: CGPoint(x: x - wing * 0.4, y: y + wing * 0.8))
            context.addQuadCurve(
                to: CGPoint(x: x + wing, y: y + wing * 0.5),
                control: CGPoint(x: x + wing * 0.4, y: y + wing * 0.8))
            context.strokePath()
        }
    }

    private mutating func mixtape() {
        let colors: [UInt32] = [0xC93A2B, 0xE4782A, 0xF0B93F, 0x2E8C88]
        let band = height * 0.13
        // The stripes step down and up again, like the print on a tape label.
        let run = height * 5
        for (index, hex) in colors.enumerated() {
            let path = CGMutablePath()
            var x = width / 2 - (width / 2 / run).rounded(.up) * run
            var isHigh = Int((width / 2 / run).rounded(.up)).isMultiple(of: 2)
            func level(_ high: Bool) -> Double { height * (high ? 0.84 : 0.54) - Double(index) * band }
            path.move(to: CGPoint(x: x, y: level(isHigh)))
            while x < width {
                let bend = x + run - height * 0.5
                path.addLine(to: CGPoint(x: bend, y: level(isHigh)))
                isHigh.toggle()
                path.addLine(to: CGPoint(x: x + run, y: level(isHigh)))
                x += run
            }
            context.addPath(path)
            context.setStrokeColor(RGBA(hex: hex).cg)
            context.setLineWidth(band + 0.4)
            context.setLineJoin(.round)
            context.strokePath()
        }
    }

    private mutating func arcade() {
        let pixel = max((height / 26).rounded(), 1)
        for _ in 0..<Int(width / 9) {
            let (x, y) = ((random(0...width) / pixel).rounded(), (random(6...26)).rounded())
            fill(
                CGRect(x: x * pixel, y: y * pixel, width: pixel, height: pixel),
                RGBA(1, 1, 1, random(0.15...0.8)))
        }
        // Drawn for Tide: a slime, a bat and a mushroom.
        let creatures: [(rows: [String], color: UInt32)] = [
            (["..####..", ".######.", "##.##.##", "########", "########", "#.#..#.#"], 0x7CFF6B),
            (["#......#", "##.##.##", "########", ".#.##.#.", "...##..."], 0xB58CFF),
            (["..####..", ".##..##.", "########", "..####..", "..#..#..", "..####.."], 0xFF5C7A),
        ]
        var x = width / 2 - (width / 2 / (height * 1.5)).rounded(.up) * height * 1.5
        var turn = 0
        while x < width {
            let (rows, color) = creatures[turn % creatures.count]
            for (row, line) in rows.enumerated() {
                for (column, mark) in line.enumerated() where mark == "#" {
                    fill(
                        CGRect(
                            x: ((x / pixel).rounded() + Double(column)) * pixel,
                            y: Double(3 + rows.count - row) * pixel, width: pixel, height: pixel),
                        RGBA(hex: color, alpha: 0.9))
                }
            }
            x += height * 1.5
            turn += 1
        }
        for column in 0...Int(width / pixel / 6) {
            let isEven = column.isMultiple(of: 2)
            fill(
                CGRect(x: Double(column) * pixel * 6, y: 0, width: pixel * 6, height: pixel * 3),
                RGBA(hex: isEven ? 0x3A2C8C : 0x2A1F6B))
        }
    }

    private mutating func greenhouse() {
        let greens: [UInt32] = [0x1F4A30, 0x2D6B3F, 0x3F8A4C, 0x67A85A]
        for index in 0..<Int(width / height * 6) {
            let length = height * random(0.5...1.05)
            let top = index.isMultiple(of: 2)
            context.saveGState()
            context.translateBy(x: random(0...width), y: top ? height * 1.06 : -height * 0.06)
            context.rotate(by: (top ? .pi : 0) + random(-0.9...0.9))
            let leaf = CGMutablePath()
            let half = length * random(0.16...0.26)
            leaf.move(to: .zero)
            leaf.addCurve(
                to: CGPoint(x: 0, y: length), control1: CGPoint(x: half * 1.6, y: length * 0.25),
                control2: CGPoint(x: half, y: length * 0.75))
            leaf.addCurve(
                to: .zero, control1: CGPoint(x: -half, y: length * 0.75),
                control2: CGPoint(x: -half * 1.6, y: length * 0.25))
            context.addPath(leaf)
            context.setFillColor(RGBA(hex: greens[Int(random(0...3.99))], alpha: 0.82).cg)
            context.fillPath()
            context.setStrokeColor(RGBA(hex: 0xD6F0A8, alpha: 0.28).cg)
            context.setLineWidth(0.7)
            context.move(to: .zero)
            context.addLine(to: CGPoint(x: 0, y: length * 0.94))
            for vein in 1..<5 {
                let y = length * Double(vein) * 0.18
                for side in [-1.0, 1] {
                    context.move(to: CGPoint(x: 0, y: y))
                    context.addLine(to: CGPoint(x: side * half * 0.8, y: y + length * 0.12))
                }
            }
            context.strokePath()
            context.restoreGState()
        }
    }

    private mutating func drive() {
        sky([RGBA(hex: 0xFFB057), RGBA(hex: 0xE8477C), RGBA(hex: 0x6A2380), RGBA(hex: 0x2A1150)])
        let ground = height * 0.22
        let sun = height * 0.46
        context.saveGState()
        context.addEllipse(
            in: CGRect(x: width / 2 - sun, y: ground - sun * 0.5, width: sun * 2, height: sun * 2))
        context.clip()
        gradient(
            [RGBA(hex: 0xFF5E7E), RGBA(hex: 0xFFE27A)], from: CGPoint(x: 0, y: ground),
            to: CGPoint(x: 0, y: ground + sun * 1.4))
        context.restoreGState()
        fill(CGRect(x: 0, y: 0, width: width, height: ground), RGBA(hex: 0x1C0B3B))
        context.setStrokeColor(RGBA(hex: 0xFF6FB5, alpha: 0.75).cg)
        context.setLineWidth(0.8)
        for step in 0...4 {
            let y = ground * (1 - pow(Double(step) / 4, 1.7))
            context.move(to: CGPoint(x: 0, y: y))
            context.addLine(to: CGPoint(x: width, y: y))
        }
        let lanes = Int(width / height)
        for lane in -lanes...lanes {
            let x = Double(lane) * height * 0.5
            context.move(to: CGPoint(x: width / 2 + x, y: ground))
            context.addLine(to: CGPoint(x: width / 2 + x * 1.35, y: 0))
        }
        context.strokePath()
        var x = random(0.2...1) * height
        while x < width {
            if abs(x - width / 2) > height * 0.8 {
                palm(at: x, ground: ground, tall: random(0.5...0.68) * height)
            }
            x += random(1.3...3) * height
        }
    }

    private func palm(at x: Double, ground: Double, tall: Double) {
        let top = CGPoint(x: x + tall * 0.12, y: ground + tall)
        context.setStrokeColor(RGBA(hex: 0x1C0B3B).cg)
        context.setLineCap(.round)
        context.setLineWidth(tall * 0.06)
        context.move(to: CGPoint(x: x, y: ground))
        context.addQuadCurve(to: top, control: CGPoint(x: x + tall * 0.02, y: ground + tall * 0.6))
        context.strokePath()
        context.setLineWidth(tall * 0.055)
        for (dx, dy) in [
            (-0.42, -0.12), (-0.36, 0.1), (-0.14, 0.22), (0.14, 0.22), (0.36, 0.1), (0.42, -0.12),
        ] {
            context.move(to: top)
            context.addQuadCurve(
                to: CGPoint(x: top.x + dx * tall, y: top.y + dy * tall - tall * 0.06),
                control: CGPoint(x: top.x + dx * tall * 0.5, y: top.y + dy * tall + tall * 0.12))
        }
        context.strokePath()
    }

    private mutating func terrazzo() {
        let stones: [UInt32] = [0xD9694A, 0xE9B44C, 0x4F8A8B, 0x2F4858, 0xE8A0A0, 0x9DB4AB, 0xB8A48C]
        for _ in 0..<Int(width / height * 26) {
            let center = CGPoint(x: random(0...width), y: random(0...height))
            let radius = height * (0.025 + 0.085 * pow(random(0...1), 1.6))
            let corners = Int(random(4...6.99))
            let turn = random(0...6)
            let path = CGMutablePath()
            for corner in 0..<corners {
                let angle = turn + Double(corner) / Double(corners) * 2 * .pi
                let reach = radius * random(0.6...1.2)
                let point = CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
                if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            context.addPath(path)
            context.setFillColor(RGBA(hex: stones[Int(random(0...6.99))], alpha: 0.88).cg)
            context.fillPath()
        }
    }

    private mutating func blueprint() {
        let cell = height / 12
        for (step, alpha, line) in [(1, 0.1, 0.5), (4, 0.24, 0.7)] {
            context.setStrokeColor(RGBA(1, 1, 1, alpha).cg)
            context.setLineWidth(line)
            for column in stride(from: 0, through: Int(width / cell), by: step) {
                context.move(to: CGPoint(x: Double(column) * cell, y: 0))
                context.addLine(to: CGPoint(x: Double(column) * cell, y: height))
            }
            for row in stride(from: 0, through: 12, by: step) {
                context.move(to: CGPoint(x: 0, y: Double(row) * cell))
                context.addLine(to: CGPoint(x: width, y: Double(row) * cell))
            }
            context.strokePath()
        }
        context.setStrokeColor(RGBA(1, 1, 1, 0.55).cg)
        context.setLineWidth(0.9)
        var x = random(0...1) * height
        var turn = 0
        while x < width {
            let middle = height * 0.5
            switch turn % 3 {
            case 0:
                for radius in [0.36, 0.24] {
                    let reach = height * radius
                    context.strokeEllipse(
                        in: CGRect(x: x - reach, y: middle - reach, width: reach * 2, height: reach * 2))
                }
                context.move(to: CGPoint(x: x - height * 0.46, y: middle))
                context.addLine(to: CGPoint(x: x + height * 0.46, y: middle))
                context.move(to: CGPoint(x: x, y: height * 0.04))
                context.addLine(to: CGPoint(x: x, y: height * 0.96))
            case 1:
                // A door and its swing.
                context.move(to: CGPoint(x: x, y: height * 0.18))
                context.addLine(to: CGPoint(x: x, y: height * 0.82))
                context.addArc(
                    center: CGPoint(x: x, y: height * 0.18), radius: height * 0.64, startAngle: .pi / 2,
                    endAngle: 0, clockwise: true)
                context.closePath()
            default:
                // A measurement with arrowheads.
                let (left, right, y) = (x - height * 0.7, x + height * 0.7, height * 0.86)
                context.move(to: CGPoint(x: left, y: y))
                context.addLine(to: CGPoint(x: right, y: y))
                for (end, side) in [(left, 1.0), (right, -1.0)] {
                    context.move(to: CGPoint(x: end + side * 4, y: y + 2.5))
                    context.addLine(to: CGPoint(x: end, y: y))
                    context.addLine(to: CGPoint(x: end + side * 4, y: y - 2.5))
                    context.move(to: CGPoint(x: end, y: height * 0.95))
                    context.addLine(to: CGPoint(x: end, y: height * 0.3))
                }
            }
            context.strokePath()
            x += height * random(1.7...2.6)
            turn += 1
        }
    }

    private mutating func stargazer() {
        sky([RGBA(hex: 0x24356E, alpha: 0.9), RGBA(hex: 0x0C1533, alpha: 0.2)])
        for _ in 0..<Int(width / 3.5) {
            circle(
                random(0...width), random(0...height), random(0.3...0.9), RGBA(1, 1, 1, random(0.25...0.9)))
        }
        var x = random(0...0.6) * height
        while x < width {
            var points: [CGPoint] = []
            for _ in 0..<Int(random(4...6.99)) {
                points.append(CGPoint(x: x, y: random(0.12...0.9) * height))
                x += random(0.3...0.62) * height
            }
            context.setStrokeColor(RGBA(hex: 0xE2B75B, alpha: 0.6).cg)
            context.setLineWidth(0.8)
            context.addLines(between: points)
            context.strokePath()
            for point in points {
                circle(point.x, point.y, 3.6, RGBA(hex: 0xE2B75B, alpha: 0.22))
                circle(point.x, point.y, 1.7, RGBA(hex: 0xFFF0C4))
            }
            x += random(0.7...1.4) * height
        }
    }

    private mutating func velvet() {
        var x = 0.0
        while x < width {
            let fold = height * random(0.26...0.5)
            context.saveGState()
            context.clip(to: CGRect(x: x, y: 0, width: fold + 0.5, height: height))
            gradient(
                [
                    RGBA(hex: 0x2E0610), RGBA(hex: 0x8E1A31), RGBA(hex: 0xB32A44), RGBA(hex: 0x6D1224),
                    RGBA(hex: 0x2E0610),
                ], from: CGPoint(x: x, y: 0), to: CGPoint(x: x + fold, y: 0))
            context.restoreGState()
            x += fold
        }
        let gold = RGBA(hex: 0xE8B85C)
        let drop = height * 0.5
        context.setLineWidth(1.6)
        context.setStrokeColor(gold.cg)
        var swag = width / 2 - (width / 2 / (height * 1.6)).rounded(.up) * height * 1.6
        while swag < width {
            // A pelmet hangs in shallow curves, with a tassel where two of them meet.
            let end = swag + height * 1.6
            let path = CGMutablePath()
            path.move(to: CGPoint(x: swag, y: height))
            path.addLine(to: CGPoint(x: swag, y: height * 0.86))
            path.addQuadCurve(
                to: CGPoint(x: end, y: height * 0.86), control: CGPoint(x: (swag + end) / 2, y: height - drop)
            )
            path.addLine(to: CGPoint(x: end, y: height))
            path.closeSubpath()
            context.addPath(path)
            context.setFillColor(RGBA(hex: 0x4A0B19, alpha: 0.88).cg)
            context.fillPath()
            context.move(to: CGPoint(x: swag, y: height * 0.86))
            context.addQuadCurve(
                to: CGPoint(x: end, y: height * 0.86), control: CGPoint(x: (swag + end) / 2, y: height - drop)
            )
            context.strokePath()
            circle(swag, height * 0.85, height * 0.035, gold)
            fill(
                CGRect(
                    x: swag - height * 0.025, y: height * 0.68, width: height * 0.05, height: height * 0.15),
                gold)
            swag = end
        }
    }
}
