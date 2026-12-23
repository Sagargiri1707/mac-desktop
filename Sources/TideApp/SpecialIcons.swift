import AppKit
import TideCore
import TideSystem

/// What live icons can react to.
struct LiveContext {
    var now: Date
    var cpuHistory: [Double]
    var isPlaying: Bool
    /// The app is working hard, and the Mac has power to spare.
    var isBusy = false
}

/// An icon Tide draws itself, showing something real.
class SpecialIcon {
    let layer = CALayer()
    var outline: CGImage? { Self.tileOutline }
    /// Whether the icon wants to know where the pointer is.
    var followsPointer: Bool { false }

    static func make(for bundleID: String, style: IconStyle) -> SpecialIcon? {
        switch bundleID {
        case "com.apple.finder": FinderIcon(style: style)
        case "com.apple.iCal": CalendarIcon(style: style)
        case "com.apple.clock": ClockIcon(style: style)
        case "com.apple.ActivityMonitor": ActivityIcon(style: style)
        case "com.spotify.client": SpotifyIcon(style: style)
        default: nil
        }
    }

    /// The colours and material this icon was built with.
    let style: IconStyle

    init(style: IconStyle) {
        self.style = style
        layer.contentsGravity = .resize
        layer.minificationFilter = .trilinear
    }

    func update(_ context: LiveContext) {}
    /// - Parameter direction: from the icon to the pointer, each axis from -1 to 1.
    func look(_ direction: CGPoint) {}
    /// The pointer has arrived on the icon.
    func greet() {}

    // MARK: Shared drawing

    /// Same proportions as macOS app icons, which leave a margin around the tile.
    static func tileRect(_ rect: CGRect) -> CGRect {
        rect.insetBy(dx: rect.width * 0.098, dy: rect.width * 0.098)
    }

    static func tilePath(_ rect: CGRect) -> NSBezierPath {
        let tile = tileRect(rect)
        return NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.235, yRadius: tile.width * 0.235)
    }

    static let tileOutline = IconRenderer.draw { rect in
        NSColor.black.setFill()
        tilePath(rect).fill()
    }

    static func tile(top: UInt32, bottom: UInt32, _ body: (CGRect) -> Void) -> CGImage? {
        IconRenderer.draw { rect in
            let path = tilePath(rect)
            NSGradient(starting: RGBA(hex: top).nsColor, ending: RGBA(hex: bottom).nsColor)?
                .draw(in: path, angle: -90)
            path.addClip()
            body(tileRect(rect))
            NSColor(white: 1, alpha: 0.28).setStroke()
            path.lineWidth = 3
            path.stroke()
        }
    }

    func styled(_ image: CGImage) -> CGImage? { IconRenderer.restyled(image, style) }

    func styledTile(top: UInt32, bottom: UInt32, _ body: (CGRect) -> Void) -> CGImage? {
        Self.tile(top: top, bottom: bottom, body).flatMap(styled)
    }

    static func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: UInt32, center: CGPoint) {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let font =
            base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        let value = NSAttributedString(
            string: string, attributes: [.font: font, .foregroundColor: RGBA(hex: color).nsColor])
        let box = value.size()
        value.draw(at: CGPoint(x: center.x - box.width / 2, y: center.y - box.height / 2))
    }
}

/// Two eyes that follow the pointer.
final class FinderIcon: SpecialIcon {
    private let pupils = [CALayer(), CALayer()]
    private var direction = CGPoint.zero
    override var followsPointer: Bool { !TileLayer.reducesMotion }

    override init(style: IconStyle) {
        super.init(style: style)
        layer.contents = Self.face.flatMap(styled)
        for pupil in pupils {
            pupil.backgroundColor = RGBA(hex: 0x0D2B33).cgColor
            layer.addSublayer(pupil)
        }
    }

    private static let face = tile(top: 0x63D6CB, bottom: 0x1E8F9C) { tile in
        NSColor.white.setFill()
        for x in [0.31, 0.69] {
            let center = CGPoint(x: tile.minX + tile.width * x, y: tile.minY + tile.height * 0.6)
            let eye = CGSize(width: tile.width * 0.27, height: tile.height * 0.34)
            NSBezierPath(
                ovalIn: CGRect(
                    x: center.x - eye.width / 2, y: center.y - eye.height / 2, width: eye.width,
                    height: eye.height)
            ).fill()
        }
        let smile = NSBezierPath()
        smile.move(to: CGPoint(x: tile.minX + tile.width * 0.33, y: tile.minY + tile.height * 0.29))
        smile.curve(
            to: CGPoint(x: tile.minX + tile.width * 0.67, y: tile.minY + tile.height * 0.29),
            controlPoint1: CGPoint(x: tile.minX + tile.width * 0.42, y: tile.minY + tile.height * 0.17),
            controlPoint2: CGPoint(x: tile.minX + tile.width * 0.58, y: tile.minY + tile.height * 0.17))
        smile.lineWidth = tile.width * 0.045
        smile.lineCapStyle = .round
        NSColor.white.setStroke()
        smile.stroke()
    }

    override func look(_ direction: CGPoint) {
        self.direction = direction
        let tile = Self.tileRect(layer.bounds)
        let size = tile.width * 0.13
        for (pupil, x) in zip(pupils, [0.31, 0.69]) {
            pupil.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            pupil.cornerRadius = size / 2
            pupil.position = CGPoint(
                x: tile.minX + tile.width * (x + 0.055 * direction.x),
                y: tile.minY + tile.height * (0.6 + 0.085 * direction.y))
        }
    }
}

final class CalendarIcon: SpecialIcon {
    private var shown: DateComponents?

    override func update(_ context: LiveContext) {
        let day = Calendar.current.dateComponents([.year, .month, .day], from: context.now)
        guard day != shown else { return }
        shown = day
        let weekday = context.now.formatted(.dateTime.weekday(.abbreviated)).uppercased()
        layer.contents = styledTile(top: 0xFFFFFF, bottom: 0xECEFF3) { tile in
            RGBA(hex: 0x3B6FD4).nsColor.setFill()
            CGRect(
                x: tile.minX, y: tile.maxY - tile.height * 0.29, width: tile.width, height: tile.height * 0.29
            )
            .fill()
            Self.text(
                weekday, size: tile.width * 0.18, weight: .bold, color: 0xFFFFFF,
                center: CGPoint(x: tile.midX, y: tile.maxY - tile.height * 0.15))
            Self.text(
                String(day.day ?? 0), size: tile.width * 0.52, weight: .semibold, color: 0x1D232B,
                center: CGPoint(x: tile.midX, y: tile.minY + tile.height * 0.35))
        }
    }
}

final class ClockIcon: SpecialIcon {
    private var shown: DateComponents?

    override func update(_ context: LiveContext) {
        let time = Calendar.current.dateComponents([.hour, .minute], from: context.now)
        guard time != shown else { return }
        shown = time
        let minute = Double(time.minute ?? 0)
        let hour = Double((time.hour ?? 0) % 12) + minute / 60
        layer.contents = styledTile(top: 0x2C323B, bottom: 0x14171C) { tile in
            let center = CGPoint(x: tile.midX, y: tile.midY)
            let radius = tile.width * 0.41
            func hand(_ turn: Double, from start: Double, to end: Double, width: Double, _ color: UInt32) {
                let angle = .pi / 2 - turn * 2 * .pi
                func point(_ r: Double) -> CGPoint {
                    CGPoint(x: center.x + cos(angle) * radius * r, y: center.y + sin(angle) * radius * r)
                }
                let line = NSBezierPath()
                line.move(to: point(start))
                line.line(to: point(end))
                line.lineWidth = tile.width * width
                line.lineCapStyle = .round
                RGBA(hex: color).nsColor.setStroke()
                line.stroke()
            }
            for tick in 0..<12 {
                let isQuarter = tick % 3 == 0
                hand(
                    Double(tick) / 12, from: isQuarter ? 0.86 : 0.92, to: 1, width: 0.025,
                    isQuarter ? 0xFFFFFF : 0x8A93A0)
            }
            hand(hour / 12, from: -0.08, to: 0.52, width: 0.06, 0xFFFFFF)
            hand(minute / 60, from: -0.1, to: 0.82, width: 0.042, 0xFFB057)
            RGBA(hex: 0xFFB057).nsColor.setFill()
            NSBezierPath(ovalIn: CGRect(x: center.x - 9, y: center.y - 9, width: 18, height: 18)).fill()
        }
    }
}

/// CPU use over the last minute.
final class ActivityIcon: SpecialIcon {
    private let line = CAShapeLayer()
    private let area = CAShapeLayer()
    private let clip = CALayer()

    override init(style: IconStyle) {
        super.init(style: style)
        layer.contents = styledTile(top: 0x20262E, bottom: 0x0E1115) { tile in
            NSColor(white: 1, alpha: 0.09).setFill()
            for row in 1...3 {
                CGRect(
                    x: tile.minX, y: tile.minY + tile.height * Double(row) / 4, width: tile.width, height: 2
                )
                .fill()
            }
        }
        clip.contents = nil
        clip.masksToBounds = true
        layer.addSublayer(clip)
        for shape in [area, line] { clip.addSublayer(shape) }
        line.fillColor = nil
        line.strokeColor = RGBA(hex: 0x5BE38A).cgColor
        line.lineJoin = .round
        area.fillColor = RGBA(hex: 0x5BE38A, alpha: 0.22).cgColor
    }

    override func update(_ context: LiveContext) {
        let tile = Self.tileRect(layer.bounds)
        clip.frame = tile
        clip.cornerRadius = tile.width * 0.235
        line.lineWidth = tile.width * 0.035
        let count = 30
        let padded = Array(repeating: 0, count: max(count - context.cpuHistory.count, 0)) + context.cpuHistory
        let points = padded.enumerated().map { index, load in
            CGPoint(
                x: tile.width * Double(index) / Double(count - 1), y: tile.height * (0.1 + 0.78 * load))
        }
        let path = CGMutablePath()
        path.addLines(between: points)
        let fill = CGMutablePath()
        fill.addLines(between: points + [CGPoint(x: tile.width, y: 0), .zero])
        for (shape, new) in [(line, path), (area, fill)] {
            if !TileLayer.reducesMotion, let old = shape.path {
                let morph = CABasicAnimation(keyPath: "path")
                morph.fromValue = old
                morph.duration = 0.5
                shape.add(morph, forKey: "path")
            }
            shape.path = new
        }
    }
}

/// A record that turns while music plays.
final class SpotifyIcon: SpecialIcon {
    private let record = CALayer()

    override init(style: IconStyle) {
        super.init(style: style)
        layer.contents = styledTile(top: 0x2BD66A, bottom: 0x12813C) { _ in }
        record.contents = IconRenderer.draw { rect in
            let disc = rect.insetBy(dx: 6, dy: 6)
            RGBA(hex: 0x111315).nsColor.setFill()
            NSBezierPath(ovalIn: disc).fill()
            for ring in stride(from: 0.12, to: 0.32, by: 0.035) {
                NSColor(white: 1, alpha: 0.1).setStroke()
                let groove = NSBezierPath(ovalIn: disc.insetBy(dx: disc.width * ring, dy: disc.width * ring))
                groove.lineWidth = 2
                groove.stroke()
            }
            // Uneven light, so the turning is visible.
            for angle in [35.0, 215.0] {
                let shine = NSBezierPath()
                shine.move(to: CGPoint(x: disc.midX, y: disc.midY))
                shine.appendArc(
                    withCenter: CGPoint(x: disc.midX, y: disc.midY), radius: disc.width / 2,
                    startAngle: angle, endAngle: angle + 28)
                shine.close()
                NSColor(white: 1, alpha: 0.13).setFill()
                shine.fill()
            }
            RGBA(hex: 0x3BE07A).nsColor.setFill()
            NSBezierPath(ovalIn: disc.insetBy(dx: disc.width * 0.34, dy: disc.width * 0.34)).fill()
            RGBA(hex: 0x111315).nsColor.setFill()
            NSBezierPath(ovalIn: disc.insetBy(dx: disc.width * 0.47, dy: disc.width * 0.47)).fill()
        }
        record.minificationFilter = .trilinear
        layer.addSublayer(record)
    }

    override func update(_ context: LiveContext) {
        let tile = Self.tileRect(layer.bounds)
        record.bounds = CGRect(x: 0, y: 0, width: tile.width * 0.84, height: tile.width * 0.84)
        record.position = CGPoint(x: tile.midX, y: tile.midY)
        let isTurning = record.animation(forKey: "turn") != nil
        let shouldTurn = context.isPlaying && !TileLayer.reducesMotion
        guard isTurning != shouldTurn else { return }
        guard shouldTurn else {
            // Stop where it is, rather than snapping back.
            if let now = record.presentation() { record.transform = now.transform }
            return record.removeAnimation(forKey: "turn")
        }
        let start = record.value(forKeyPath: "transform.rotation.z") as? Double ?? 0
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = start
        turn.toValue = start - 2 * .pi
        turn.duration = 3
        turn.repeatCount = .infinity
        turn.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        record.add(turn, forKey: "turn")
    }
}
