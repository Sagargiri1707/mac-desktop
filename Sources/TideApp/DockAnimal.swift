import AppKit
import TideCore

/// One animal living on the Dock's top edge. `AnimalMind` decides; this draws.
///
/// Drawn from simple shapes on a 100 by 80 grid, looking right, with its feet at the bottom.
final class DockAnimal {
    let animal: Animal
    let layer = CALayer()
    private(set) var mind: AnimalMind
    /// Called when the animal sets off, so the Dock starts drawing frames.
    var onMove: () -> Void = {}
    /// Where the other animals are or are going.
    var others: () -> [Double] = { [] }

    private var random = SystemRandomNumberGenerator()
    private var spots: [AnimalSpot] = []
    private var unit = 54.0
    private var isAwake = true
    /// A click gets even a sleeping animal up, for one run.
    private var isRoused = false
    private var resting: Task<Void, Never>?
    private var pose: AnimalMind.Act?
    private let body = CALayer()
    private let coat: Coat

    init(_ animal: Animal, x: Double, unit: Double) {
        self.animal = animal
        self.unit = unit
        mind = AnimalMind(animal, x: x)
        coat = Coat(animal)
        layer.bounds = CGRect(x: 0, y: 0, width: 100, height: 80)
        layer.anchorPoint = CGPoint(x: 0.5, y: 0)
        layer.zPosition = 40
        body.frame = layer.bounds
        layer.addSublayer(body)
        draw(.sit)
        restThenDecide()
    }

    /// - Parameter isAwake: false in Low Power Mode, with Reduce Motion or with animation off. It then sleeps.
    func update(spots new: [AnimalSpot], unit newUnit: Double, isAwake newAwake: Bool) {
        let woke = newAwake != isAwake
        guard new != spots || newUnit != unit || woke else { return }
        (spots, unit, isAwake) = (new, newUnit, newAwake)
        let before = mind.act
        // A sleeping animal notices nothing.
        if isAwake { mind.notice(spots, avoiding: others(), unit: unit) } else { mind.stay(on: spots) }
        if woke || mind.act != before { settle() }
    }

    func step(_ seconds: Double) {
        guard isMoving else { return }
        mind.step(seconds, unit: unit, using: &random)
        if !mind.isMoving {
            isRoused = false
            settle()
        }
    }

    var isMoving: Bool { mind.isMoving && (isAwake || isRoused) }

    /// Clicked: it jumps and runs somewhere else.
    func startle() {
        resting?.cancel()
        isRoused = true
        mind.startle(spots, avoiding: others(), unit: unit, using: &random)
        // With Reduce Motion it is simply there.
        if TileLayer.reducesMotion { mind.step(60, unit: unit, using: &random) }
        if !mind.isMoving { isRoused = false }
        settle()
        onMove()
    }

    /// Whether a point in the Dock's view is on the animal. A sleeping one lies low.
    func contains(_ point: CGPoint) -> Bool {
        var box = layer.frame.insetBy(dx: layer.frame.width * 0.08, dy: 0)
        if pose == .nap { box.size.height *= 0.6 }
        return box.contains(point)
    }

    func place(at point: CGPoint) {
        layer.position = point
        let scale = unit * animal.size / 100
        layer.transform = CATransform3DMakeScale(mind.facesRight ? scale : -scale, scale, 1)
    }

    /// Draws the animal standing on `floor`, for a picture of the Dock.
    func drawAtRest(in context: CGContext, floor: Double) {
        let scale = unit * animal.size / 100
        context.saveGState()
        context.translateBy(x: mind.x, y: floor - 1)
        context.scaleBy(x: mind.facesRight ? scale : -scale, y: scale)
        context.translateBy(x: -layer.bounds.midX, y: 0)
        layer.render(in: context)
        context.restoreGState()
    }

    /// Shows what the mind chose and plans the next decision.
    private func settle() {
        draw(isAwake || isRoused ? mind.act : .nap)
        if isMoving { onMove() } else { restThenDecide() }
    }

    private func restThenDecide() {
        resting?.cancel()
        guard isAwake else { return }
        resting = Task { [weak self, rest = mind.rest] in
            // A flick of the tail now and then, so a sitting animal is not a statue.
            try? await Task.sleep(for: .seconds(rest / 2))
            guard !Task.isCancelled else { return }
            self?.fidget()
            try? await Task.sleep(for: .seconds(rest / 2))
            guard !Task.isCancelled, let self else { return }
            mind.decide(spots, avoiding: others(), unit: unit, using: &random)
            settle()
        }
    }

    #if DEBUG
        func decideNow() {
            resting?.cancel()
            mind.decide(spots, avoiding: others(), unit: unit, using: &random)
            settle()
        }
    #endif

    // MARK: Drawing

    private func draw(_ act: AnimalMind.Act) {
        if act == .run && pose != .run { leap() }
        guard act != pose || act == .nap else { return }
        pose = act
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for part in body.sublayers ?? [] { part.removeFromSuperlayer() }
        switch (act, animal) {
        case (.sit, .elephant): drawSittingElephant()
        case (.walk, .elephant), (.run, .elephant): drawWalkingElephant(stride: act == .run ? 0.34 : 0.95)
        case (.nap, .elephant): drawNappingElephant()
        case (.sit, _): drawSitting()
        case (.walk, _), (.run, _): drawWalking(stride: act == .run ? 0.2 : 0.62)
        case (.nap, _): drawNapping()
        }
        CATransaction.commit()
    }

    // MARK: Cats, large and small

    private func drawSitting() {
        let tail = limb(from: (32, 7), (12, -2), (0, 12), (7, 26), width: 7, tip: coat.tailTip)
        tail.name = "tail"
        body.addSublayer(tail)
        let back = CGMutablePath()
        back.move(to: CGPoint(x: 26, y: 1))
        back.addCurve(
            to: CGPoint(x: 47, y: 52), control1: CGPoint(x: 14, y: 26), control2: CGPoint(x: 30, y: 50))
        back.addCurve(
            to: CGPoint(x: 66, y: 1), control1: CGPoint(x: 64, y: 50), control2: CGPoint(x: 68, y: 20))
        back.closeSubpath()
        fill(back, coat.fur, outline: true)
        fill(ellipse(48, 14, 15, 26), coat.cream)
        pattern(
            on: body, stripes: [((26, 38), (36, 36)), ((25, 30), (36, 28)), ((26, 22), (35, 21))],
            spots: [(31, 20), (29, 30), (36, 36), (39, 25), (36, 44)])
        fill(ellipse(24, 0, 22, 15), coat.fur, outline: true)
        pattern(on: body, stripes: [], spots: [(33, 9), (40, 6)])
        fill(ellipse(50, 0, 13, 8), coat.cream, outline: true)
        fill(ellipse(60, 0, 13, 8), coat.cream, outline: true)
        addHead(at: CGPoint(x: 56, y: 57), eyesOpen: true)
    }

    private func drawWalking(stride: Double) {
        let tail = limb(from: (20, 38), (6, 42), (2, 54), (9, 68), width: 7, tip: coat.tailTip)
        swing(tail, by: 0.16, every: stride * 1.6)
        body.addSublayer(tail)
        for (x, isNear, starts) in [
            (32.0, false, true), (66, false, false), (25, true, false), (59, true, true),
        ] {
            let leg = leg(at: x, top: 27, width: 10, color: isNear ? coat.fur : coat.shade)
            swing(leg, by: stride < 0.4 ? 0.75 : 0.42, every: stride, startsForward: starts)
            body.addSublayer(leg)
        }
        fill(
            CGPath(
                roundedRect: CGRect(x: 15, y: 20, width: 58, height: 29), cornerWidth: 14, cornerHeight: 14,
                transform: nil), coat.fur, outline: true)
        fill(ellipse(24, 21, 40, 9), coat.cream)
        pattern(
            on: body, stripes: [28, 38, 48, 58].map { x in ((x, 48), (x - 2, 37)) },
            spots: [(23, 40), (31, 43), (38, 37), (45, 43), (52, 37), (59, 43), (30, 33), (62, 34)])
        let head = addHead(at: CGPoint(x: 77, y: 52), eyesOpen: true)
        nod(head, every: stride)
    }

    private func drawNapping() {
        let loaf = CGMutablePath()
        loaf.move(to: CGPoint(x: 14, y: 1))
        loaf.addCurve(
            to: CGPoint(x: 44, y: 37), control1: CGPoint(x: 0, y: 22), control2: CGPoint(x: 22, y: 37))
        loaf.addCurve(
            to: CGPoint(x: 80, y: 1), control1: CGPoint(x: 70, y: 37), control2: CGPoint(x: 88, y: 18))
        loaf.closeSubpath()
        let back = addBack(loaf, around: 46)
        pattern(
            on: back, stripes: [26, 36, 46].map { x in ((x, 34), (x - 3, 24)) },
            spots: [(22, 22), (30, 29), (38, 22), (45, 30), (52, 22), (28, 14), (44, 13)])
        addHead(at: CGPoint(x: 70, y: 18), eyesOpen: false)
        body.addSublayer(limb(from: (16, 5), (28, 1), (42, 3), (54, 5), width: 7, tip: coat.tailTip))
    }

    @discardableResult
    private func addHead(at center: CGPoint, eyesOpen: Bool) -> CALayer {
        let head = CALayer()
        head.position = center
        for side in [-1.0, 1] {
            if animal == .cat {
                head.addSublayer(ear([(17, 5), (16, 24), (4, 14)], side, coat.fur, outline: true))
                head.addSublayer(ear([(14, 9), (14, 18), (8, 13)], side, coat.pink))
            } else {
                head.addSublayer(shape(ellipse(side * 13 - 7, 7, 14, 14), fill: coat.fur, outline: true))
                head.addSublayer(shape(ellipse(side * 13 - 3.5, 10, 7, 7), fill: coat.mark))
            }
        }
        head.addSublayer(shape(ellipse(-19, -15, 38, 31), fill: coat.fur, outline: true))
        if animal == .tiger {
            // White brows and cheeks, and bars on the cheeks.
            for x in [-6.0, 10] { head.addSublayer(shape(ellipse(x - 5, 1, 10, 10), fill: coat.cream)) }
            for (from, to) in [
                ((-18.0, 1.0), (-12.0, 0.0)), ((-17, -6), (-11, -5)), ((18, 1), (14.5, 0)),
                ((17, -6), (13.5, -5)),
            ] { head.addSublayer(mark(from, to, width: 2.6)) }
        }
        head.addSublayer(shape(ellipse(-8, -13, 20, 13), fill: coat.cream))
        pattern(
            on: head, stripes: [((-4, 14.5), (-3, 9)), ((2, 15), (2, 9)), ((8, 14.5), (7, 9))],
            spots: [(-4, 11), (2, 9), (8, 11), (-13, 3), (16, 3)], size: 0.75)
        for x in [-6.0, 10] { addEye(to: head, x: x, y: 1, isOpen: eyesOpen) }
        head.addSublayer(shape(ellipse(-0.5, -6, 5, 3.6), fill: coat.pink))
        body.addSublayer(head)
        return head
    }

    private func ear(_ points: [(Double, Double)], _ side: Double, _ color: CGColor, outline: Bool = false)
        -> CAShapeLayer
    {
        let path = CGMutablePath()
        path.addLines(between: points.map { CGPoint(x: side * $0.0, y: $0.1) })
        path.closeSubpath()
        return shape(path, fill: color, outline: outline)
    }

    /// Stripes or spots, whichever this animal has.
    private func pattern(
        on part: CALayer, stripes: [((Double, Double), (Double, Double))], spots: [(Double, Double)],
        size: Double = 1
    ) {
        if animal == .leopard {
            for (x, y) in spots {
                let radius = 3.1 * size
                part.addSublayer(
                    shape(ellipse(x - radius, y - radius, radius * 2, radius * 1.8), fill: coat.mark))
                part.addSublayer(
                    shape(ellipse(x - radius / 2, y - radius / 2, radius, radius * 0.8), fill: coat.shade))
            }
        } else {
            for (from, to) in stripes {
                part.addSublayer(mark(from, to, width: (animal == .tiger ? 4 : 3.5) * size))
            }
        }
    }

    // MARK: Elephant

    private func drawWalkingElephant(stride: Double) {
        let tail = limb(from: (13, 50), (6, 46), (5, 38), (7, 30), width: 3, tip: coat.ink)
        swing(tail, by: 0.25, every: stride)
        body.addSublayer(tail)
        for (x, isNear, starts) in [
            (31.0, false, true), (62, false, false), (21, true, false), (53, true, true),
        ] {
            let leg = leg(at: x, top: 30, width: 15, color: isNear ? coat.fur : coat.shade)
            for toe in [-3.5, 1.5] { leg.addSublayer(shape(ellipse(x + toe, 0.8, 4, 3.4), fill: coat.cream)) }
            swing(leg, by: stride < 0.5 ? 0.42 : 0.24, every: stride, startsForward: starts)
            body.addSublayer(leg)
        }
        fill(
            CGPath(
                roundedRect: CGRect(x: 10, y: 20, width: 60, height: 44), cornerWidth: 21, cornerHeight: 21,
                transform: nil), coat.fur, outline: true)
        let head = addElephantHead(at: CGPoint(x: 72, y: 54), eyesOpen: true, trunk: .hanging)
        nod(head, every: stride)
    }

    private func drawSittingElephant() {
        let tail = limb(from: (18, 10), (10, 8), (5, 4), (2, 6), width: 3, tip: coat.ink)
        tail.name = "tail"
        body.addSublayer(tail)
        let back = CGMutablePath()
        back.move(to: CGPoint(x: 16, y: 1))
        back.addCurve(
            to: CGPoint(x: 46, y: 60), control1: CGPoint(x: 6, y: 32), control2: CGPoint(x: 24, y: 60))
        back.addCurve(
            to: CGPoint(x: 70, y: 1), control1: CGPoint(x: 70, y: 58), control2: CGPoint(x: 74, y: 24))
        back.closeSubpath()
        fill(back, coat.fur, outline: true)
        fill(ellipse(36, 5, 26, 34), coat.shade)
        for x in [18.0, 50] {
            fill(ellipse(x, 0, 24, 16), coat.fur, outline: true)
            for toe in [15.0, 19] { fill(ellipse(x + toe, 2.5 + (toe - 15) * 0.6, 3.6, 4.4), coat.cream) }
        }
        addElephantHead(at: CGPoint(x: 56, y: 58), eyesOpen: true, trunk: .raised)
    }

    private func drawNappingElephant() {
        let hill = CGMutablePath()
        hill.move(to: CGPoint(x: 6, y: 1))
        hill.addCurve(
            to: CGPoint(x: 38, y: 46), control1: CGPoint(x: -4, y: 28), control2: CGPoint(x: 14, y: 46))
        hill.addCurve(
            to: CGPoint(x: 74, y: 1), control1: CGPoint(x: 64, y: 46), control2: CGPoint(x: 80, y: 20))
        hill.closeSubpath()
        addBack(hill, around: 40)
        fill(ellipse(10, 0, 22, 11), coat.fur, outline: true)
        addElephantHead(at: CGPoint(x: 66, y: 21), eyesOpen: false, trunk: .resting)
    }

    private enum Trunk { case hanging, raised, resting }

    @discardableResult
    private func addElephantHead(at center: CGPoint, eyesOpen: Bool, trunk: Trunk) -> CALayer {
        let head = CALayer()
        head.position = center
        let nose =
            switch trunk {
            case .hanging: limb(from: (13, -2), (24, -12), (17, -30), (23, -40), width: 8.5)
            case .raised: limb(from: (13, -4), (30, -12), (34, 2), (28, 14), width: 8.5)
            case .resting: limb(from: (12, -8), (18, -18), (26, -17), (33, -15), width: 8.5)
            }
        if trunk == .hanging { swing(nose, by: 0.1, every: 1.9) }
        head.addSublayer(nose)
        head.addSublayer(shape(ellipse(-18, -17, 38, 37), fill: coat.fur, outline: true))
        // The trunk grows out of the face, so cover the outline between them.
        head.addSublayer(shape(ellipse(6, -11, 12, 13), fill: coat.fur))
        let tusk = CGMutablePath()
        tusk.move(to: CGPoint(x: 5, y: -10))
        tusk.addQuadCurve(to: CGPoint(x: 18, y: -15), control: CGPoint(x: 10, y: -19))
        tusk.addQuadCurve(to: CGPoint(x: 10, y: -8), control: CGPoint(x: 13, y: -12))
        tusk.closeSubpath()
        head.addSublayer(shape(tusk, fill: coat.cream, outline: true))
        addEye(to: head, x: 8, y: 4, isOpen: eyesOpen)
        let ear = shape(ellipse(-31, -16, 28, 34), fill: coat.fur, outline: true, at: CGPoint(x: -8, y: 8))
        ear.addSublayer(shape(ellipse(-26.5, -11, 19, 25), fill: coat.pink))
        head.addSublayer(ear)
        body.addSublayer(head)
        return head
    }

    // MARK: Shared parts

    private func addEye(to head: CALayer, x: Double, y: Double, isOpen: Bool) {
        if isOpen {
            head.addSublayer(shape(ellipse(x - 3, y - 3, 6, 8), fill: coat.ink))
            head.addSublayer(shape(ellipse(x - 0.5, y + 1, 2.4, 2.8), fill: CGColor(gray: 1, alpha: 1)))
        } else {
            let lid = shape(
                curve((x - 4, y), (x - 2, y - 3), (x + 2, y - 3), (x + 4, y)))
            lid.strokeColor = coat.ink
            lid.lineWidth = 2.2
            head.addSublayer(lid)
        }
    }

    @discardableResult
    private func addBack(_ path: CGPath, around x: Double) -> CALayer {
        let back = shape(path, fill: coat.fur, outline: true, at: CGPoint(x: x, y: 0))
        back.name = "back"
        body.addSublayer(back)
        if isAwake { breathe(back) }
        return back
    }

    private func leg(at x: Double, top: Double, width: Double, color: CGColor) -> CAShapeLayer {
        let box = CGRect(x: x - width / 2, y: 0, width: width, height: top + 3)
        let path = CGPath(roundedRect: box, cornerWidth: 5, cornerHeight: 5, transform: nil)
        return shape(path, fill: color, outline: true, at: CGPoint(x: x, y: top))
    }

    private func nod(_ head: CALayer, every stride: Double) {
        let bob = CABasicAnimation(keyPath: "position.y")
        bob.byValue = 2
        repeating(bob, stride / 2, on: head)
    }

    // MARK: Motion

    private func swing(_ part: CALayer, by angle: Double, every seconds: Double, startsForward: Bool = true) {
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = startsForward ? angle : -angle
        turn.toValue = startsForward ? -angle : angle
        repeating(turn, seconds / 2, on: part)
    }

    private func repeating(
        _ animation: CABasicAnimation, _ seconds: Double, times: Float = .infinity, on part: CALayer
    ) {
        animation.duration = seconds
        animation.autoreverses = true
        animation.repeatCount = times
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        part.add(animation, forKey: "motion")
    }

    /// Only a few breaths at a time: moving without end would keep the display busy for the whole nap.
    private func breathe(_ back: CALayer) {
        let breath = CABasicAnimation(keyPath: "transform.scale.y")
        breath.toValue = 1.08
        repeating(breath, 1.5, times: 2, on: back)
    }

    private func fidget() {
        if pose == .nap, let back = body.sublayers?.first(where: { $0.name == "back" }) { breathe(back) }
        guard pose == .sit, let tail = body.sublayers?.first(where: { $0.name == "tail" }) else { return }
        let flick = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        flick.values = [0, -0.35, 0.12, -0.28, 0].map { $0 * (animal == .elephant ? 0.4 : 1) }
        flick.duration = 1.4
        flick.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
        tail.add(flick, forKey: "flick")
    }

    /// A fright: straight up, then off.
    private func leap() {
        let jump = CABasicAnimation(keyPath: "position.y")
        jump.byValue = animal == .elephant ? 10 : 26
        jump.duration = 0.13
        jump.autoreverses = true
        jump.timingFunction = CAMediaTimingFunction(name: .easeOut)
        body.add(jump, forKey: "leap")
    }

    // MARK: Shapes

    private func fill(_ path: CGPath, _ color: CGColor, outline: Bool = false) {
        body.addSublayer(shape(path, fill: color, outline: outline))
    }

    private func mark(_ from: (Double, Double), _ to: (Double, Double), width: Double) -> CAShapeLayer {
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: from.0, y: from.1), CGPoint(x: to.0, y: to.1)])
        let line = shape(path)
        line.strokeColor = coat.mark
        line.lineWidth = width
        return line
    }

    private func ellipse(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x, y: y, width: width, height: height), transform: nil)
    }

    private func curve(
        _ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ d: (Double, Double)
    ) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: a.0, y: a.1))
        path.addCurve(
            to: CGPoint(x: d.0, y: d.1), control1: CGPoint(x: b.0, y: b.1), control2: CGPoint(x: c.0, y: c.1))
        return path
    }

    /// A tail or trunk: a thick, outlined curve that turns around its first point.
    private func limb(
        from a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ d: (Double, Double),
        width: Double, tip: CGColor? = nil
    ) -> CAShapeLayer {
        let path = curve(a, b, c, d)
        let outline = shape(path, at: CGPoint(x: a.0, y: a.1))
        outline.strokeColor = coat.ink
        outline.lineWidth = width + 3.4
        let inside = shape(path)
        inside.strokeColor = coat.fur
        inside.lineWidth = width
        outline.addSublayer(inside)
        if let tip {
            let end = shape(path)
            end.strokeColor = tip
            end.lineWidth = width
            end.strokeStart = 0.8
            outline.addSublayer(end)
        }
        return outline
    }

    /// - Parameter joint: The point the shape turns around.
    private func shape(
        _ path: CGPath, fill: CGColor? = nil, outline: Bool = false, at joint: CGPoint = .zero
    ) -> CAShapeLayer {
        let part = CAShapeLayer()
        part.contentsScale = 3
        part.path = path
        part.fillColor = fill
        part.lineCap = .round
        part.lineJoin = .round
        if outline {
            part.strokeColor = coat.ink
            part.lineWidth = 2
        }
        part.bounds = CGRect(origin: joint, size: .zero)
        part.position = joint
        return part
    }
}

/// An animal's colours.
private struct Coat {
    let fur, shade, mark, cream, ink, pink: CGColor
    var tailTip: CGColor?

    init(_ animal: Animal) {
        func color(_ hex: UInt32) -> CGColor { RGBA(hex: hex).cgColor }
        (fur, shade, mark) =
            switch animal {
            case .cat: (color(0xF6A544), color(0xD27B22), color(0xD27B22))
            case .tiger: (color(0xF58A1F), color(0xC9650F), color(0x2B1A10))
            case .leopard: (color(0xF2C463), color(0xCB9238), color(0x4A2E16))
            case .elephant: (color(0x9AA6B8), color(0x7C889B), color(0x7C889B))
            }
        cream = color(animal == .elephant ? 0xFFF8EA : 0xFFF0DA)
        ink = color(animal == .elephant ? 0x333B49 : 0x4A2A12)
        pink = color(animal == .elephant ? 0xD9A6B0 : 0xF28B94)
        tailTip = animal == .tiger || animal == .leopard ? mark : nil
    }
}
