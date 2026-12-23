import AppKit
import TideCore
import TideSystem

/// Slow motion that repeats. It runs at 30 frames per second, inside the system's own drawing process.
private func slow(_ animation: CAAnimation, _ duration: Double, offset: Double = 0) -> CAAnimation {
    animation.duration = duration
    animation.repeatCount = .infinity
    animation.timeOffset = offset
    animation.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
    return animation
}

/// A coloured light around the Dock's edge while music plays.
final class MusicGlow {
    let layer = CALayer()
    private var rings: [CALayer] = []
    private var isPulsing = false

    init() {
        layer.opacity = 0
        // Nested outlines fade outwards. A real blur would have to be redrawn on every frame.
        for alpha in [1, 0.55, 0.32, 0.18, 0.09] {
            let ring = CALayer()
            ring.cornerCurve = .continuous
            ring.borderWidth = 1.6
            ring.opacity = Float(alpha)
            rings.append(ring)
            layer.addSublayer(ring)
        }
    }

    func place(around rect: CGRect, radius: CGFloat) {
        layer.frame = rect
        for (index, ring) in rings.enumerated() {
            let gap = CGFloat(index) * 1.5
            ring.frame = CGRect(origin: .zero, size: rect.size).insetBy(dx: -gap, dy: -gap)
            ring.cornerRadius = radius + gap
        }
    }

    /// - Parameter color: nil when nothing plays.
    func show(_ color: RGBA?, pulses: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.8)
        if let color { for ring in rings { ring.borderColor = color.cgColor } }
        let opacity: Float = color == nil ? 0 : 1
        if layer.opacity != opacity { layer.opacity = opacity }
        CATransaction.commit()
        let pulses = pulses && color != nil
        guard pulses != isPulsing else { return }
        isPulsing = pulses
        guard pulses else {
            for ring in rings { ring.removeAnimation(forKey: "pulse") }
            return
        }
        for ring in rings {
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = ring.opacity
            pulse.toValue = ring.opacity * 0.3
            pulse.autoreverses = true
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            ring.add(slow(pulse, 1.4), forKey: "pulse")
        }
    }
}

/// Rain, snow or sunlight moving inside the weather widget.
final class SkyLayer {
    let layer = CALayer()
    private var shown: SkyMotion?
    private var color: RGBA?

    init(size: CGSize) {
        layer.frame = CGRect(origin: .zero, size: size)
        layer.cornerRadius = size.height * 0.24
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
    }

    func show(_ motion: SkyMotion?, color new: RGBA) {
        guard motion != shown || new != color else { return }
        shown = motion
        color = new
        for old in layer.sublayers ?? [] { old.removeFromSuperlayer() }
        switch motion {
        case .rain: fall(count: 12, size: CGSize(width: 1.2, height: 8), seconds: 0.85, drift: -4, color: new)
        case .snow: fall(count: 12, size: CGSize(width: 3, height: 3), seconds: 4.5, drift: 7, color: new)
        case .sun: shine()
        case nil: break
        }
    }

    private func fall(count: Int, size: CGSize, seconds: Double, drift: CGFloat, color: RGBA) {
        let box = layer.bounds
        for index in 0..<count {
            let drop = CALayer()
            drop.bounds = CGRect(origin: .zero, size: size)
            drop.cornerRadius = size.width / 2
            drop.backgroundColor = color.cgColor
            drop.opacity = 0.55
            // Spread evenly but out of order, so it does not look like a pattern.
            let x = box.width * (Double(index * 5 % count) + 0.5) / Double(count)
            drop.position = CGPoint(x: x, y: -size.height)
            layer.addSublayer(drop)
            let path = CABasicAnimation(keyPath: "position")
            path.fromValue = CGPoint(x: x, y: box.height + size.height)
            path.toValue = CGPoint(x: x + drift, y: -size.height)
            let pace = seconds * (1 + 0.25 * Double(index % 3))
            drop.add(slow(path, pace, offset: pace * Double(index) / Double(count)), forKey: "fall")
        }
    }

    private func shine() {
        let reach = layer.bounds.width
        let fan = CAShapeLayer()
        let path = CGMutablePath()
        for index in 0..<10 {
            let angle = Double(index) / 10 * 2 * .pi
            path.move(to: .zero)
            path.addArc(
                center: .zero, radius: reach, startAngle: angle, endAngle: angle + 0.24, clockwise: false)
            path.closeSubpath()
        }
        fan.path = path
        fan.fillColor = RGBA(hex: 0xFFC83D, alpha: 0.2).cgColor
        fan.position = CGPoint(x: layer.bounds.height * 0.4, y: layer.bounds.height * 0.5)
        layer.addSublayer(fan)
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.byValue = -2 * Double.pi
        fan.add(slow(turn, 40), forKey: "turn")
    }
}

/// Snowflakes, petals or leaves that come down over the Dock while it is pointed at.
final class DriftLayer {
    let layer = CALayer()
    private var shown: Vibe?
    private var pictures: [Vibe: [CGImage]] = [:]

    func show(_ vibe: Vibe?, over area: CGRect) {
        guard vibe != shown else { return }
        shown = vibe
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.6)
        for old in layer.sublayers ?? [] { old.opacity = 0 }
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                for old in self.layer.sublayers ?? [] where old.opacity == 0 { old.removeFromSuperlayer() }
            }
        }
        CATransaction.commit()
        guard let vibe else { return }
        let pieces = pictures[vibe] ?? Self.pieces(vibe)
        pictures[vibe] = pieces
        guard !pieces.isEmpty else { return }
        let sheet = CALayer()
        sheet.frame = area
        layer.addSublayer(sheet)
        let count = Int(area.width / 38)
        for index in 0..<count {
            let piece = CALayer()
            piece.contents = pieces[index % pieces.count]
            let side = 7 + CGFloat(index * 7 % 5) * 1.5
            piece.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            piece.position = CGPoint(x: 0, y: -30)
            sheet.addSublayer(piece)
            let x = area.width * (Double(index * 13 % count) + 0.5) / Double(count)
            let pace = 4.5 + Double(index * 5 % 7) * 0.5
            let offset = pace * Double(index * 3 % count) / Double(count)
            let path = CAKeyframeAnimation(keyPath: "position")
            path.values = [(0.0, 1.0), (14, 0.66), (-6, 0.33), (10, 0)].map { sway, part in
                CGPoint(x: x + sway, y: part * area.height)
            }
            path.calculationMode = .cubic
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.byValue = index.isMultiple(of: 2) ? 2 * Double.pi : -2 * Double.pi
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.95, 0.95, 0]
            fade.keyTimes = [0, 0.15, 0.8, 1]
            for (key, motion) in [("path", path), ("turn", turn), ("fade", fade)]
                as [(String, CAPropertyAnimation)]
            {
                motion.duration = pace
                motion.repeatCount = .infinity
                motion.timeOffset = offset
                piece.add(motion, forKey: key)
            }
        }
        let arrive = CABasicAnimation(keyPath: "opacity")
        arrive.fromValue = 0
        arrive.duration = 0.6
        sheet.add(arrive, forKey: "arrive")
    }

    private static func pieces(_ vibe: Vibe) -> [CGImage] {
        func piece(_ draw: (CGContext) -> Void) -> CGImage? {
            guard
                let context = CGContext(
                    data: nil, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            context.translateBy(x: 24, y: 24)
            draw(context)
            return context.makeImage()
        }
        func petal(_ hex: UInt32) -> CGImage? {
            piece {
                $0.setFillColor(RGBA(hex: hex).cgColor)
                $0.fillEllipse(in: CGRect(x: -11, y: -20, width: 22, height: 40))
            }
        }
        switch vibe {
        case .snow, .mountains:
            return [
                piece {
                    $0.setFillColor(CGColor(gray: 1, alpha: 0.95))
                    $0.fillEllipse(in: CGRect(x: -14, y: -14, width: 28, height: 28))
                }
            ].compactMap { $0 }
        case .spring: return [petal(0xFFB3D1), petal(0xFFFFFF), petal(0xFF8FBC)].compactMap { $0 }
        case .summer: return [petal(0xFFC527), petal(0xFFE27A)].compactMap { $0 }
        case .autumn:
            return ([0xC8401F, 0xE67A1E, 0xF2B030] as [UInt32]).compactMap { hex in
                piece { VibeScene.leaf(in: $0, radius: 22, color: RGBA(hex: hex)) }
            }
        case .beach, .auto, .off: return []
        }
    }
}

/// Steam and a note rising from an app that just gave its memory back.
final class Relief {
    let layer = CALayer()

    init(size: CGFloat, text: String, theme: Theme) {
        let now = CACurrentMediaTime()
        if !TileLayer.reducesMotion {
            for index in 0..<8 {
                let puff = CAGradientLayer()
                puff.type = .radial
                puff.startPoint = CGPoint(x: 0.5, y: 0.5)
                puff.endPoint = CGPoint(x: 1, y: 1)
                puff.colors = [0.85, 0.5, 0].map { CGColor(gray: 1, alpha: $0) }
                puff.bounds = CGRect(x: 0, y: 0, width: size * 0.5, height: size * 0.5)
                puff.opacity = 0
                let side = (Double(index * 3 % 8) / 7 - 0.5) * size
                let rise = CABasicAnimation(keyPath: "position")
                rise.fromValue = CGPoint(x: side * 0.5, y: -size * 0.25)
                rise.toValue = CGPoint(x: side * 1.3, y: size * (0.7 + 0.12 * Double(index % 3)))
                let grow = CABasicAnimation(keyPath: "transform.scale")
                grow.fromValue = 0.4
                grow.toValue = 1.7
                let fade = CAKeyframeAnimation(keyPath: "opacity")
                fade.values = [0, 0.9, 0]
                fade.keyTimes = [0, 0.25, 1]
                let group = CAAnimationGroup()
                group.animations = [rise, grow, fade]
                group.duration = 1.5
                group.timingFunction = CAMediaTimingFunction(name: .easeOut)
                group.beginTime = now + Double(index) * 0.09
                puff.add(group, forKey: "rise")
                layer.addSublayer(puff)
            }
        }
        let note = Pill()
        note.set(text, size: 12, color: theme.labelText, background: theme.labelBackground)
        note.layer.position = CGPoint(x: 0, y: size * 0.55)
        note.layer.opacity = 0
        let appear = CAKeyframeAnimation(keyPath: "opacity")
        appear.values = [0, 1, 1, 0]
        appear.keyTimes = [0, 0.1, 0.8, 1]
        appear.duration = 2.6
        note.layer.add(appear, forKey: "appear")
        if !TileLayer.reducesMotion {
            let lift = CABasicAnimation(keyPath: "position.y")
            lift.fromValue = size * 0.1
            lift.toValue = size * 0.55
            lift.duration = 0.7
            lift.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            note.layer.add(lift, forKey: "lift")
        }
        layer.addSublayer(note.layer)
        layer.zPosition = 90
        Task { [layer] in
            try? await Task.sleep(for: .seconds(2.6))
            layer.removeFromSuperlayer()
        }
    }
}
