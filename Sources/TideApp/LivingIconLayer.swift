import AppKit
import TideCore
import TideSystem

/// An app's own icon whose symbol moves over its tile.
final class LivingIconLayer: SpecialIcon {
    private let motion: LivingIcon.Motion
    private let parts: IconParts
    private let pieces: [CALayer]
    private var direction = CGPoint.zero
    private var angle = 0.0

    override var outline: CGImage? { parts.whole }
    override var followsPointer: Bool { !TileLayer.reducesMotion }

    init(_ parts: IconParts, motion: LivingIcon.Motion, style: IconStyle) {
        self.motion = motion
        self.parts = parts
        pieces = parts.pieces.map { image in
            let piece = CALayer()
            piece.contents = image
            piece.contentsGravity = .resize
            piece.minificationFilter = .trilinear
            piece.allowsEdgeAntialiasing = true
            piece.anchorPoint = parts.center
            return piece
        }
        super.init(style: style)
        layer.contents = parts.plate
        for piece in pieces { layer.addSublayer(piece) }
    }

    /// The part that turns or leans. Chrome's middle only looks around.
    private var body: [CALayer] { motion == .eye ? [pieces[0]] : pieces }

    override func look(_ direction: CGPoint) {
        let size = layer.bounds.width
        if pieces[0].bounds.width != size {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for piece in pieces {
                piece.bounds = layer.bounds
                piece.position = CGPoint(x: size * parts.center.x, y: size * parts.center.y)
            }
            CATransaction.commit()
        }
        // Movement too small to see is not worth waking the display for.
        guard hypot(direction.x - self.direction.x, direction.y - self.direction.y) > 0.015 else { return }
        self.direction = direction
        switch motion {
        case .drawn: break
        case .eye:
            pieces[1].transform = CATransform3DMakeTranslation(
                direction.x * size * 0.042, direction.y * size * 0.042, 0)
            turn(to: -direction.x * 0.3)
        case .compass:
            // Right on top of the icon there is no direction to point in.
            guard hypot(direction.x, direction.y) > 0.12 else { return }
            // The needle is drawn pointing up and to the right. Take the short way round.
            let wanted = atan2(direction.y, direction.x) - .pi / 4
            turn(to: angle + remainder(wanted - angle, 2 * .pi))
        case .spin: turn(to: -direction.x * 0.3)
        case .ring, .dance, .bob: turn(to: -direction.x * 0.14)
        case .lean, .caret:
            var lean = CATransform3DIdentity
            lean.m34 = -1 / (size * 3)
            lean = CATransform3DRotate(lean, direction.x * 0.5, 0, 1, 0)
            lean = CATransform3DRotate(lean, -direction.y * 0.35, 1, 0, 0)
            for piece in body { piece.transform = lean }
        }
    }

    private func turn(to angle: Double) {
        self.angle = angle
        for piece in body { piece.setValue(angle, forKeyPath: "transform.rotation.z") }
    }

    // MARK: Pointed at

    override func greet() {
        guard !TileLayer.reducesMotion, body[0].animation(forKey: "greet") == nil else { return }
        let size = layer.bounds.width
        switch motion {
        case .drawn: break
        case .eye, .spin:
            guard body[0].animation(forKey: "work") == nil else { return }
            let spin = CASpringAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 2 * Double.pi
            spin.toValue = 0
            spin.damping = 15
            spin.stiffness = 70
            spin.duration = spin.settlingDuration
            play(spin)
        case .compass: swing([0, 0.7, -0.45, 0.25, -0.12, 0], over: 1.1)
        case .ring: swing([0, 0.26, -0.24, 0.22, -0.2, 0.14, -0.08, 0], over: 0.7)
        case .bob: swing([0, 0.2, -0.17, 0.12, -0.08, 0.03, 0], over: 1.9)
        case .dance: swing([0, 0.22, -0.2, 0.14, -0.08, 0], over: 1)
        case .lean, .caret:
            let jump = CAKeyframeAnimation(keyPath: "position.y")
            jump.values = [0, size * 0.09, 0, size * 0.035, 0]
            jump.keyTimes = [0, 0.3, 0.6, 0.8, 1]
            jump.duration = 0.62
            jump.timingFunctions = [.easeOut, .easeIn, .easeOut, .easeIn].map(
                CAMediaTimingFunction.init(name:))
            play(jump)
            guard motion == .caret else { return }
            let blink = CAKeyframeAnimation(keyPath: "opacity")
            blink.values = [0, 1]
            blink.keyTimes = [0, 0.5, 1]
            blink.calculationMode = .discrete
            blink.duration = 0.9
            blink.repeatCount = 4
            pieces[1].add(blink, forKey: "blink")
        }
    }

    private func swing(_ angles: [Double], over duration: Double) {
        let swing = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        swing.values = angles
        swing.calculationMode = .cubic
        swing.duration = duration
        play(swing)
    }

    /// Adds to wherever the symbol already leans, so nothing jumps.
    private func play(_ animation: CAPropertyAnimation) {
        animation.isAdditive = true
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        for piece in body { piece.add(animation, forKey: "greet") }
    }

    // MARK: At work

    override func update(_ context: LiveContext) {
        let animation: CAPropertyAnimation?
        switch motion {
        case .spin where context.isBusy, .eye where context.isBusy:
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi
            spin.duration = 5
            animation = spin
        case .dance where context.isPlaying:
            let sway = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            sway.values = [0, 0.16, 0, -0.16, 0]
            sway.calculationMode = .cubic
            sway.duration = 1.2
            animation = sway
        default: animation = nil
        }
        let isWorking = body[0].animation(forKey: "work") != nil
        guard let animation, !TileLayer.reducesMotion else {
            guard isWorking, let now = body[0].presentation() else { return }
            // Finish the turn gently instead of snapping back.
            let current = now.value(forKeyPath: "transform.rotation.z") as? Double ?? angle
            let settle = CABasicAnimation(keyPath: "transform.rotation.z")
            settle.fromValue = remainder(current - angle, 2 * .pi)
            settle.toValue = 0
            settle.duration = 0.6
            settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for piece in body { piece.removeAnimation(forKey: "work") }
            return play(settle)
        }
        guard !isWorking else { return }
        animation.isAdditive = true
        animation.repeatCount = .infinity
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        for piece in body { piece.add(animation, forKey: "work") }
    }
}
