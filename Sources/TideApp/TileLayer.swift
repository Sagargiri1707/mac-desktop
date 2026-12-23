import AppKit
import TideCore
import TideSystem

nonisolated extension RGBA {
    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}

/// Text in a rounded pill, used for memory amounts, badges and names.
final class Pill {
    let layer = CALayer()
    private let text = CATextLayer()

    init() {
        text.alignmentMode = .center
        text.contentsScale = 4
        layer.addSublayer(text)
    }

    /// Returns the size the pill needs.
    @discardableResult
    func set(
        _ string: String, size: CGFloat, color: RGBA, background: RGBA, minimumWidth: CGFloat = 0,
        lettering: Lettering = .rounded
    )
        -> CGSize
    {
        let font = lettering.font(size, .bold)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color.nsColor]
        let value = NSAttributedString(string: string, attributes: attributes)
        let measured = value.size()
        let height = ceil(measured.height + size * 0.2)
        let width = max(ceil(measured.width + size * 0.9), height, minimumWidth)
        text.string = value
        text.frame = CGRect(
            x: 0, y: (height - measured.height) / 2, width: width, height: ceil(measured.height))
        layer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        layer.cornerRadius = height / 2
        layer.backgroundColor = background.cgColor
        return layer.bounds.size
    }
}

/// One icon with everything that can sit on it.
///
/// Drawn at a fixed size; the Dock moves and scales the whole layer, which the graphics hardware does.
final class TileLayer {
    let layer = CALayer()
    /// Moves for launch and busy animations, leaving the outer layer to the Dock.
    private let body = CALayer()
    private let glow = CAGradientLayer()
    private let icon = CALayer()
    private let water = CALayer()
    private let waterMask = CALayer()
    private let wave = CAShapeLayer()
    private let sheen = CAGradientLayer()
    private let sheenMask = CALayer()
    private let memoryPill = Pill()
    private let badgePill = Pill()
    private let dot = CALayer()
    private let face = CALayer()
    private var faceText: String?
    private var isAsleep = false
    /// What the vibe leaves on the icon.
    private let topping = CALayer()
    private var vibe: Vibe?
    private var drops: [CAShapeLayer] = []
    private var lastSweat = 0.0
    private(set) var special: SpecialIcon?

    private let size: CGFloat
    private var theme: Theme
    private var memory: MemoryDisplay?
    private var badge: String?
    private var isBusy = false
    static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(size: CGFloat, theme: Theme) {
        self.size = size
        self.theme = theme
        let box = CGRect(x: 0, y: 0, width: size, height: size)
        layer.bounds = box
        layer.anchorPoint = CGPoint(x: 0.5, y: 0)
        body.frame = box
        layer.addSublayer(body)

        glow.type = .radial
        glow.frame = box.insetBy(dx: -size * 0.32, dy: -size * 0.32)
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.colors = [0.95, 0.75, 0].map { alpha in
            var color = Theme.warning
            color.alpha = alpha
            return color.cgColor
        }
        glow.locations = [0.2, 0.42, 0.72]
        glow.opacity = 0

        for layer in [icon, waterMask, sheenMask] {
            layer.frame = box
            layer.contentsGravity = .resizeAspect
            layer.minificationFilter = .trilinear
        }
        water.frame = box
        water.mask = waterMask
        water.opacity = 0
        wave.frame = CGRect(x: 0, y: -size * 1.1, width: size * 3, height: size * 1.1)
        wave.path = Self.wavePath(size: size)
        water.addSublayer(wave)

        sheen.frame = box
        sheen.startPoint = CGPoint(x: 0, y: 0.7)
        sheen.endPoint = CGPoint(x: 1, y: 0.3)
        sheen.colors = [0, 0.55, 0].map { CGColor(gray: 1, alpha: $0) }
        sheen.locations = [-0.4, -0.2, 0]
        sheen.mask = sheenMask
        sheen.isHidden = true

        topping.frame = box
        topping.minificationFilter = .trilinear
        for layer in [glow, icon, water, topping, sheen, memoryPill.layer, badgePill.layer] {
            body.addSublayer(layer)
        }
        // Opposite corner from the unread count.
        face.bounds = CGRect(x: 0, y: 0, width: size * 0.42, height: size * 0.42)
        face.position = CGPoint(x: size * 0.12, y: size * 0.88)
        face.minificationFilter = .trilinear
        face.opacity = 0
        for part in [(0.34, 0.09), (0.56, 0.12), (0.7, 0.08)] {
            let drop = CAShapeLayer()
            drop.path = Self.dropPath(width: size * part.1)
            drop.fillColor = RGBA(hex: 0x7FD4FF).cgColor
            drop.strokeColor = CGColor(gray: 1, alpha: 0.85)
            drop.lineWidth = 0.75
            drop.position = CGPoint(x: size * part.0, y: size * 0.86)
            drop.opacity = 0
            drops.append(drop)
            body.addSublayer(drop)
        }
        body.addSublayer(face)
        memoryPill.layer.opacity = 0
        badgePill.layer.opacity = 0
        dot.bounds = CGRect(x: 0, y: 0, width: 4.5, height: 4.5)
        dot.cornerRadius = 2.25
        dot.position = CGPoint(x: size / 2, y: -5)
        dot.opacity = 0
        layer.addSublayer(dot)
        apply(theme)
    }

    func apply(_ theme: Theme) {
        self.theme = theme
        var color = theme.fill
        color.alpha = 0.56
        wave.fillColor = color.cgColor
        wave.strokeColor = CGColor(gray: 1, alpha: 0.75)
        wave.lineWidth = 1
        dot.backgroundColor = theme.indicator.cgColor
        // Keeps a white dot visible on snow or sand.
        dot.shadowColor = .black
        dot.shadowOpacity = theme.isLight && theme.id != .clear ? 0 : 0.55
        dot.shadowRadius = 1.2
        dot.shadowOffset = .zero
        if let memory {
            memoryPill.set(
                memory.label, size: labelSize, color: theme.labelText, background: theme.labelBackground,
                lettering: theme.lettering)
        }
    }

    func setIcon(_ image: CGImage) {
        guard icon.contents.map({ $0 as AnyObject !== image }) ?? true else { return }
        if icon.contents != nil && !Self.reducesMotion { fade(icon, "contents", 0.25) }
        for layer in [icon, waterMask, sheenMask] { layer.contents = image }
        drawTopping()
    }

    /// Replaces the still icon with a live one, or removes it.
    func setSpecial(_ new: SpecialIcon?) {
        special?.layer.removeFromSuperlayer()
        special = new
        icon.isHidden = new != nil
        guard let new else { return }
        new.layer.frame = CGRect(x: 0, y: 0, width: size, height: size)
        body.insertSublayer(new.layer, above: icon)
        new.look(.zero)
        for layer in [waterMask, sheenMask] { layer.contents = new.outline }
        new.layer.opacity = icon.opacity
        drawTopping()
    }

    /// Hides the unread count while a picture is taken for sharing.
    func withoutBadge(_ take: () -> Void) {
        badgePill.layer.isHidden = true
        take()
        badgePill.layer.isHidden = false
    }

    // MARK: Readings

    private var labelSize: CGFloat { max(size * 0.2, 9) }

    func show(
        memory new: MemoryDisplay?, badge newBadge: String?, isRunning: Bool, heat newHeat: Heat?,
        isAsleep: Bool,
        animates: Bool
    ) {
        showFace(heat: newHeat, isAsleep: isAsleep)
        doze(isAsleep)
        if let newHeat, animates { newHeat == .burning ? flicker() : sweat() }
        let running: Float = isRunning ? 1 : 0
        if dot.opacity != running { fade(dot, "opacity", 0.3) { $0.opacity = running } }
        showMemory(new)
        showBadge(newBadge)
    }

    private func showMemory(_ new: MemoryDisplay?) {
        guard new != memory else { return }
        let old = memory
        memory = new
        let isShown: Float = new == nil ? 0 : 1
        for (part, opacity) in [(water, isShown), (memoryPill.layer, isShown), (glow, isShown * 0.8)]
        where part.opacity != opacity {
            // Slow enough to see the water drain away.
            fade(part, "opacity", new == nil ? 1.4 : 0.6) { $0.opacity = opacity }
        }
        let level = new?.level ?? 0
        if let new {
            let pill = memoryPill.set(
                new.label, size: labelSize, color: theme.labelText, background: theme.labelBackground,
                lettering: theme.lettering)
            memoryPill.layer.position = CGPoint(x: size / 2, y: pill.height / 2 - size * 0.02)
        }
        // Keep the surface inside the icon, so a full icon still shows its waterline.
        let target = CGFloat(level) * size * 0.86 - wave.bounds.height / 2 + size * 0.02
        let duration = Self.reducesMotion ? 0 : 1.1
        animate(wave, "position.y", to: target, duration)
        if abs(level - (old?.level ?? 0)) > 0.01 && !Self.reducesMotion {
            let drift = CABasicAnimation(keyPath: "position.x")
            drift.byValue = -size
            drift.duration = 2.4
            drift.timingFunction = CAMediaTimingFunction(name: .easeOut)
            wave.add(drift, forKey: "drift")
        }
    }

    private func showBadge(_ new: String?) {
        guard new != badge else { return }
        let isNew = badge == nil || new.map { $0 != badge } == true
        badge = new
        fade(badgePill.layer, "opacity", 0.2) { $0.opacity = new == nil ? 0 : 1 }
        guard let new else { return }
        let pill = badgePill.set(
            new, size: max(size * 0.2, 9), color: RGBA(1, 1, 1), background: RGBA(hex: 0xE5322D))
        badgePill.layer.position = CGPoint(
            x: size - pill.width / 2 + size * 0.06, y: size - pill.height / 2 + size * 0.04)
        if isNew { pop(badgePill.layer) }
    }

    // MARK: Sweating

    /// Drops roll down the icon and the face trembles. Runs in short bursts, so it costs nothing in between.
    private func sweat() {
        let now = CACurrentMediaTime()
        guard !Self.reducesMotion, now - lastSweat > 5 else { return }
        lastSweat = now
        for (index, drop) in drops.enumerated() {
            let roll = CABasicAnimation(keyPath: "position.y")
            roll.byValue = -size * (0.5 + 0.08 * Double(index % 2))
            roll.timingFunction = CAMediaTimingFunction(controlPoints: 0.6, 0, 0.9, 0.6)
            let appear = CAKeyframeAnimation(keyPath: "opacity")
            appear.values = [0, 1, 1, 0]
            appear.keyTimes = [0, 0.18, 0.75, 1]
            let grow = CAKeyframeAnimation(keyPath: "transform.scale")
            grow.values = [0.2, 1, 1]
            grow.keyTimes = [0, 0.3, 1]
            let group = CAAnimationGroup()
            group.animations = [roll, appear, grow]
            group.duration = 1.5
            group.beginTime = now + Double(index) * 0.38
            drop.add(group, forKey: "sweat")
        }
        let tremble = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tremble.values = (0...24).map { (step: Int) -> Double in
            let part = Double(step) / 24
            return sin(part * 8 * Double.pi) * 0.16 * (1 - part)
        }
        tremble.duration = 1.3
        face.add(tremble, forKey: "tremble")
    }

    /// The flame leaps and settles, in short bursts like the sweat.
    private func flicker() {
        let now = CACurrentMediaTime()
        guard !Self.reducesMotion, now - lastSweat > 5 else { return }
        lastSweat = now
        let leap = CAKeyframeAnimation(keyPath: "transform")
        leap.values = (0...40).map { (step: Int) -> NSValue in
            let part = Double(step) / 40
            let wave = sin(part * 14 * Double.pi) * (1 - part)
            let stretch = CATransform3DMakeScale(1 - wave * 0.1, 1 + wave * 0.2, 1)
            return NSValue(caTransform3D: CATransform3DRotate(stretch, wave * 0.1, 0, 0, 1))
        }
        leap.duration = 1.9
        face.add(leap, forKey: "tremble")
    }

    // MARK: Faces

    private func showFace(heat: Heat?, isAsleep: Bool) {
        // A heavy app that is also asleep keeps its heat face, because that is the more useful warning.
        let text = heat?.face ?? (isAsleep ? "💤" : nil)
        guard text != faceText else { return }
        faceText = text
        fade(face, "opacity", 0.4) { $0.opacity = text == nil ? 0 : 1 }
        guard let text else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        face.contents = Self.picture(of: text)
        CATransaction.commit()
        pop(face)
    }

    private func doze(_ new: Bool) {
        guard new != isAsleep else { return }
        isAsleep = new
        for layer in [icon, special?.layer].compactMap({ $0 }) {
            fade(layer, "opacity", new ? 1.5 : 0.3) { $0.opacity = new ? 0.45 : 1 }
        }
    }

    private static var pictures: [String: CGImage] = [:]
    private static func picture(of emoji: String) -> CGImage? {
        if let known = pictures[emoji] { return known }
        let image = IconRenderer.draw { rect in
            let text = NSAttributedString(
                string: emoji, attributes: [.font: NSFont.systemFont(ofSize: rect.width * 0.78)])
            let box = text.size()
            text.draw(at: CGPoint(x: rect.midX - box.width / 2, y: rect.midY - box.height / 2))
        }
        pictures[emoji] = image
        return image
    }

    // MARK: Vibe

    func setVibe(_ new: Vibe?) {
        guard new != vibe else { return }
        vibe = new
        drawTopping()
    }

    private func drawTopping() {
        guard let vibe, let shape = sheenMask.contents else {
            if topping.contents != nil { topping.contents = nil }
            return
        }
        // Core Animation stores the picture untyped, and only pictures are ever put there.
        let image = shape as! CGImage
        Task { [weak self] in
            let cap = await Task.detached(priority: .utility) { IconRenderer.topping(vibe, on: image) }.value
            guard let self, self.vibe == vibe, sheenMask.contents.map({ $0 as AnyObject === image }) == true
            else {
                return
            }
            if topping.contents == nil && !Self.reducesMotion { fade(topping, "contents", 1.2) }
            topping.contents = cap
        }
    }

    /// Two small jumps for a new message.
    func hop() {
        guard !Self.reducesMotion, body.animation(forKey: "launch") == nil else { return }
        let hop = CAKeyframeAnimation(keyPath: "position.y")
        hop.values = (0...48).map { (step: Int) -> Double in
            let part = Double(step) / 48
            let (local, height) = part < 0.62 ? (part / 0.62, 0.3) : ((part - 0.62) / 0.38, 0.1)
            return 4 * local * (1 - local) * height * size
        }
        hop.isAdditive = true
        hop.duration = 0.72
        body.add(hop, forKey: "hop")
    }

    private func pop(_ layer: CALayer) {
        guard !Self.reducesMotion else { return }
        let pop = CASpringAnimation(keyPath: "transform.scale")
        pop.fromValue = 0.4
        pop.toValue = 1
        pop.damping = 13
        pop.stiffness = 260
        pop.duration = pop.settlingDuration
        layer.add(pop, forKey: "pop")
    }

    /// A round drop with its point at the top.
    private static func dropPath(width: CGFloat) -> CGPath {
        let radius = width / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: radius * 2.4))
        path.addCurve(
            to: CGPoint(x: radius, y: 0), control1: CGPoint(x: radius * 0.3, y: radius * 1.5),
            control2: CGPoint(x: radius, y: radius * 0.8))
        path.addArc(center: .zero, radius: radius, startAngle: 0, endAngle: .pi, clockwise: true)
        path.addCurve(
            to: CGPoint(x: 0, y: radius * 2.4), control1: CGPoint(x: -radius, y: radius * 0.8),
            control2: CGPoint(x: -radius * 0.3, y: radius * 1.5))
        return path
    }

    // MARK: Shared animations

    /// A band of light crosses the icon.
    func shine() {
        guard !Self.reducesMotion else { return }
        sheen.isHidden = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            if self?.sheen.animation(forKey: "shine") == nil { self?.sheen.isHidden = true }
        }
        let sweep = CABasicAnimation(keyPath: "locations")
        sweep.fromValue = [-0.4, -0.2, 0]
        sweep.toValue = [1, 1.2, 1.4]
        sweep.duration = 0.75
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sheen.add(sweep, forKey: "shine")
        CATransaction.commit()
    }

    func startLaunching() {
        guard !Self.reducesMotion, body.animation(forKey: "launch") == nil else { return }
        // A squash, a leap and a soft landing, sampled finely enough to stay smooth.
        let hop = CAKeyframeAnimation(keyPath: "transform")
        let steps = 40
        hop.values = (0...steps).map { step in
            let t = Double(step) / Double(steps)
            let height = 4 * t * (1 - t)
            let squash = pow(1 - height, 6) * 0.1
            var transform = CATransform3DMakeTranslation(0, size * 0.42 * height - size * squash / 2, 0)
            transform = CATransform3DScale(transform, 1 + squash, 1 - squash, 1)
            return NSValue(caTransform3D: transform)
        }
        hop.calculationMode = .linear
        hop.duration = 0.68
        hop.repeatCount = 15
        body.add(hop, forKey: "launch")
    }

    func stopLaunching() {
        guard let presented = body.presentation(), body.animation(forKey: "launch") != nil else { return }
        let settle = CASpringAnimation(keyPath: "transform")
        settle.fromValue = NSValue(caTransform3D: presented.transform)
        settle.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        settle.damping = 16
        settle.stiffness = 220
        settle.duration = settle.settlingDuration
        body.removeAnimation(forKey: "launch")
        body.add(settle, forKey: "settle")
    }

    /// The icon breathes gently while its app works hard.
    func setBusy(_ busy: Bool) {
        let busy = busy && !Self.reducesMotion
        guard busy != isBusy else { return }
        isBusy = busy
        guard busy else {
            if let now = icon.presentation()?.value(forKeyPath: "transform.scale") as? Double {
                breathe(from: now, to: 1, repeats: false)
            }
            return
        }
        breathe(from: 1, to: 0.94, repeats: true)
    }

    private func breathe(from: Double, to: Double, repeats: Bool) {
        let breath = CABasicAnimation(keyPath: "transform.scale")
        breath.fromValue = from
        breath.toValue = to
        breath.duration = repeats ? 0.9 : 0.3
        breath.autoreverses = repeats
        breath.repeatCount = repeats ? .infinity : 0
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // Slow motion looks smooth at 30 frames per second and costs a quarter of the energy.
        breath.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        for layer in [icon, special?.layer].compactMap({ $0 }) { layer.add(breath, forKey: "breathe") }
    }

    // MARK: Helpers

    private func fade<Layer: CALayer>(
        _ layer: Layer, _ key: String, _ duration: Double, _ edit: (Layer) -> Void = { _ in }
    ) {
        let transition = CATransition()
        transition.duration = duration
        transition.type = .fade
        if key == "contents" {
            layer.add(transition, forKey: "fade")
        } else {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = (layer.presentation() ?? layer).value(forKeyPath: key)
            edit(layer)
            animation.duration = duration
            layer.add(animation, forKey: key)
        }
    }

    private func animate(_ layer: CALayer, _ key: String, to value: CGFloat, _ duration: Double) {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = (layer.presentation() ?? layer).value(forKeyPath: key)
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.setValue(value, forKeyPath: key)
        if duration > 0 { layer.add(animation, forKey: key) }
    }

    private static func wavePath(size: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let (width, top) = (size * 3, size * 1.1)
        path.move(to: CGPoint(x: -4, y: -4))
        path.addLine(to: CGPoint(x: -4, y: top))
        for x in stride(from: CGFloat(0), through: width, by: 2) {
            path.addLine(to: CGPoint(x: x, y: top + sin(x / size * 2 * .pi) * size * 0.028))
        }
        path.addLine(to: CGPoint(x: width + 4, y: -4))
        path.closeSubpath()
        return path
    }
}
