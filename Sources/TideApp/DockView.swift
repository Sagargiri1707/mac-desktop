import AppKit
import SwiftUI
import TideCore
import TideSystem

/// Draws the Dock and turns mouse input into actions.
///
/// Every moving thing is a spring stepped once per display refresh. When all springs settle the display link
/// stops, so a still Dock costs nothing.
final class DockView: NSView {
    private final class Node {
        var tile: Tile
        let icon: TileLayer
        let line = CALayer()
        /// Set for widgets, which are wider than an icon.
        var widget: CALayer?
        var sky: SkyLayer?
        /// Set for spacers, which show themselves only while the Layouts settings are open.
        var outline: CAShapeLayer?
        var layer: CALayer { widget ?? icon.layer }
        var x: Spring
        var presence = Spring(0, speed: 16)
        var lift = Spring(0, speed: 30)
        var press = Spring(1, speed: 40)
        var isLeaving = false

        init(tile: Tile, icon: TileLayer, x: Double) {
            self.tile = tile
            self.icon = icon
            self.x = Spring(x, speed: 18)
        }

        var isSettled: Bool { x.isSettled && presence.isSettled && lift.isSettled && press.isSettled }
        func step(_ seconds: Double) {
            x.step(seconds)
            presence.step(seconds)
            lift.step(seconds)
            press.step(seconds)
        }
    }

    /// The background behind one group of tiles. A Dock that is not split has a single one.
    private final class Box {
        let glass = NSGlassEffectView()
        let bar = CALayer()
        /// The theme's picture. It stays still while the box moves over it.
        let scene = CALayer()
        let vibe = CALayer()
        /// Edges, measured like the tiles from the middle of the resting Dock.
        var left = Spring(0, speed: 18)
        var right = Spring(0, speed: 18)
        var isShown = false {
            didSet {
                glass.isHidden = !isShown
                bar.isHidden = !isShown
            }
        }

        init() {
            glass.style = .clear
            glass.contentView = NSView()
            bar.cornerCurve = .continuous
            bar.masksToBounds = true
            bar.addSublayer(scene)
            bar.addSublayer(vibe)
            glass.isHidden = true
            bar.isHidden = true
        }

        var isSettled: Bool { left.isSettled && right.isSettled }
    }

    private struct Drag {
        let node: Node
        let start: CGPoint
        /// Where the tile would land, counted among the other tiles. Nil when it would be removed.
        var slot: Int?
    }

    /// Gap to the screen edge, close to Apple's own.
    private static let margin = 5.0
    private static let emptyTrash = NSImage(named: NSImage.trashEmptyName).flatMap(IconRenderer.fitted)
    private static let fullTrash = NSImage(named: NSImage.trashFullName).flatMap(IconRenderer.fitted)
    let state: AppState
    var showSettings: (_ iconBundleID: String?) -> Void = { _ in }
    var showWidgetSettings: () -> Void = {}
    var showShareCard: () -> Void = {}

    private let canvas = NSView()
    private let boxes = Dictionary(uniqueKeysWithValues: TileGroup.allCases.map { ($0, Box()) })
    private var paintedVibe: (vibe: Vibe?, size: CGSize)?
    private let drift = DriftLayer()
    private var paintedScene: (id: ThemeID, size: CGSize)?
    private let nameTag = Pill()
    private let musicGlow = MusicGlow()
    private(set) var animals: [DockAnimal] = []
    private var nodes: [String: Node] = [:]
    private var order: [Node] = []
    private var size = 54.0
    private var link: CADisplayLink?
    private var lastFrame: Double?
    private var wasStill = false
    private var drawingLimit = Float.infinity

    private var hover = Spring(0, speed: 16)
    private var pointer = Spring(0, speed: 70)
    private var halfWidth = Spring(0, speed: 18)
    private var concealment = Spring(0, speed: 14)
    private(set) var isHovering = false
    private var hoveredID: String?
    private var pressed: Node?
    private var pressPoint = CGPoint.zero
    private var drag: Drag?
    /// Gap shown while something is dragged in from outside.
    private var incomingSlot: Int?
    private var isPlaying = false
    private var hasAppeared = false
    private(set) var frameStats = FrameStats()
    func resetFrameStats() { frameStats = FrameStats() }

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
        for box in boxes.values { addSubview(box.glass) }
        canvas.wantsLayer = true
        canvas.layer?.masksToBounds = false
        addSubview(canvas)
        canvas.layer?.addSublayer(musicGlow.layer)
        drift.layer.zPosition = 30
        canvas.layer?.addSublayer(drift.layer)
        for box in boxes.values { canvas.layer?.addSublayer(box.bar) }
        nameTag.layer.opacity = 0
        nameTag.layer.zPosition = 100
        canvas.layer?.addSublayer(nameTag.layer)
        registerForDraggedTypes([.fileURL])
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
                owner: self))
        setAccessibilityRole(.toolbar)
        setAccessibilityLabel("Tide Dock")
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        // Moving the glass asks for layout on every frame, so only a new size may rebuild the Dock.
        guard canvas.frame != bounds else { return }
        canvas.frame = bounds
        rebuild()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = window == nil ? nil : displayLink(target: self, selector: #selector(frame(_:)))
        link?.add(to: .main, forMode: .common)
        wake()
    }

    // MARK: Content

    /// Brings the layers in line with the state. Safe to call at any time.
    func rebuild() {
        guard bounds.width > 0 else { return }
        let settings = state.settings
        let tiles = state.tiles
        let units = tiles.reduce(0) { $0 + $1.widthUnits * 1.16 }
        let newSize = fittingIconSize(
            wanted: settings.iconSize, units: units, magnification: settings.magnification,
            available: bounds.width - 40
        ).rounded()
        if newSize != size {
            size = newSize
            for node in nodes.values { remove(node) }
            nodes = [:]
            order = []
        }
        let theme = state.theme
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let sceneSize = CGSize(width: bounds.width, height: (size * 1.36).rounded())
        if paintedScene?.id != theme.id || paintedScene?.size != sceneSize {
            paintedScene = (theme.id, sceneSize)
            let picture = ThemeScene.image(theme.id, size: sceneSize)
            for box in boxes.values { box.scene.contents = picture }
        }
        let vibe = state.vibe
        if paintedVibe?.vibe != vibe || paintedVibe?.size != sceneSize {
            paintedVibe = (vibe, sceneSize)
            let picture = vibe.flatMap { VibeScene.image($0, size: sceneSize) }
            for box in boxes.values { box.vibe.contents = picture }
        }
        for bar in boxes.values.map(\.bar) {
            bar.backgroundColor = theme.background.cgColor
            bar.borderColor = theme.edge.cgColor
            bar.borderWidth = settings.showsBorder ? 1 : 0
        }
        CATransaction.commit()

        let isFirst = nodes.isEmpty
        let wanted = Set(tiles.map(\.id))
        for (id, node) in nodes where !wanted.contains(id) && node !== drag?.node {
            node.isLeaving = true
            node.presence.target = 0
        }
        order = tiles.map { tile in
            let node = nodes[tile.id] ?? makeNode(tile, theme: theme)
            node.isLeaving = false
            node.presence.target = 1
            node.tile = tile
            style(node, theme: theme)
            return node
        }
        // The label of a tile that has just gone would stay on screen.
        if let hoveredID, !wanted.contains(hoveredID) { setHovered(nil) }
        placeTargets()
        if isFirst {
            for node in order {
                node.x.jump(to: node.x.target)
                // Icons grow in once, at launch, and not again when the size changes.
                if hasAppeared { node.presence.jump(to: 1) }
            }
            hasAppeared = true
            halfWidth.jump(to: halfWidth.target)
            for box in boxes.values {
                box.left.jump(to: box.left.target)
                box.right.jump(to: box.right.target)
            }
        }
        updateOutlines()
        showReadings()
        updateAccessibility()
        wake()
    }

    private func makeNode(_ tile: Tile, theme: Theme) -> Node {
        let icon = TileLayer(size: size, theme: theme)
        let node = Node(tile: tile, icon: icon, x: 0)
        let isLine = tile.kind == .divider
        if case .widget = tile.kind {
            let layer = CALayer()
            layer.bounds = CGRect(origin: .zero, size: widgetSize(tile))
            layer.anchorPoint = CGPoint(x: 0.5, y: 0)
            layer.minificationFilter = .trilinear
            node.widget = layer
            if tile.kind == .widget(.weather) {
                let sky = SkyLayer(size: layer.bounds.size)
                layer.addSublayer(sky.layer)
                node.sky = sky
            }
        }
        if tile.kind == .spacer { addOutline(to: node) }
        canvas.layer?.addSublayer(isLine ? node.line : node.layer)
        nodes[tile.id] = node
        // New tiles grow in place instead of flying in from the middle.
        let index = state.tiles.firstIndex { $0.id == tile.id } ?? 0
        node.x.jump(to: restCenters(widths: state.tiles.map { width($0) })[index])
        return node
    }

    private func addOutline(to node: Node) {
        let box = CGRect(x: 0, y: 0, width: size * 0.4, height: size * 0.92)
        let layer = CALayer()
        layer.bounds = box
        layer.anchorPoint = CGPoint(x: 0.5, y: 0)
        let outline = CAShapeLayer()
        outline.path = CGPath(
            roundedRect: box.insetBy(dx: 1, dy: 1), cornerWidth: size * 0.12, cornerHeight: size * 0.12,
            transform: nil)
        outline.lineWidth = 1.5
        outline.lineDashPattern = [4, 3]
        outline.contentsScale = 3
        outline.opacity = 0
        layer.addSublayer(outline)
        node.widget = layer
        node.outline = outline
    }

    private func updateOutlines() {
        for node in order {
            guard let outline = node.outline else { continue }
            let color = state.theme.indicator.cgColor
            outline.strokeColor = color
            outline.fillColor = color.copy(alpha: 0.16)
            let isShown = state.isArranging || hoveredID == node.tile.id || drag?.node === node
            if outline.opacity != (isShown ? 1 : 0) { outline.opacity = isShown ? 1 : 0 }
        }
    }

    private func style(_ node: Node, theme: Theme) {
        node.icon.apply(theme)
        node.icon.setVibe(state.vibe)
        switch node.tile.kind {
        case .app(let bundleID, let path, let pid):
            let style = state.style(for: bundleID)
            let custom = state.config.styles[bundleID]
            let hasOwnPicture = custom?.imageFile != nil || custom?.keepsOriginal == true
            let motion = hasOwnPicture ? nil : state.settings.livingMotion(for: bundleID)
            if let motion {
                if node.icon.special?.style != style { bringToLife(node, bundleID, path, style, motion) }
            } else if node.icon.special != nil {
                node.icon.setSpecial(nil)
            }
            load(node, path: path, style: style)
            if pid != nil { node.icon.stopLaunching() }
        case .folder(let path): load(node, path: path, style: IconStyle())
        case .trash:
            // Looking inside the Trash needs Full Disk Access, but Apple's Dock notes whether it is full.
            if let image = AppleDockSettings.isTrashFull ? Self.fullTrash : Self.emptyTrash {
                node.icon.setIcon(image)
            }
        case .divider:
            node.line.backgroundColor = theme.indicator.cgColor.copy(alpha: 0.35)
        case .widget(let kind): draw(kind, on: node)
        case .spacer: break
        }
    }

    private func bringToLife(
        _ node: Node, _ bundleID: String, _ path: String, _ style: IconStyle, _ motion: LivingIcon.Motion
    ) {
        if let special = SpecialIcon.make(for: bundleID, style: style) {
            return node.icon.setSpecial(special)
        }
        state.icons.parts(path: path, style: style, motion: motion) { [weak self, weak node] parts in
            // Settings may have changed while the icon was being taken apart.
            guard let self, let node, node.tile.bundleID == bundleID, node.icon.special?.style != style,
                state.style(for: bundleID) == style, state.settings.livingMotion(for: bundleID) != nil,
                state.config.styles[bundleID]?.keepsOriginal != true
            else { return }
            node.icon.setSpecial(LivingIconLayer(parts, motion: motion, style: style))
        }
    }

    private func widgetSize(_ tile: Tile) -> CGSize {
        CGSize(width: (width(tile) - size * 0.16).rounded(), height: size)
    }

    /// Draws one widget again because its facts changed.
    func redraw(_ kind: WidgetKind) {
        for node in order where node.tile.kind == .widget(kind) { draw(kind, on: node) }
        updateAmbience()
    }

    private func face(of kind: WidgetKind, for node: Node) -> WidgetFace {
        WidgetFace(
            kind: kind, center: state.widgets, settings: state.config.widgets,
            cpu: state.readings.cpuHistory.last, theme: state.theme, size: widgetSize(node.tile))
    }

    private func draw(_ kind: WidgetKind, on node: Node) {
        let renderer = ImageRenderer(content: face(of: kind, for: node))
        renderer.scale = (window?.backingScaleFactor ?? 2) * 1.5
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        node.widget?.contents = renderer.cgImage
        CATransaction.commit()
    }

    private func load(_ node: Node, path: String, style: IconStyle) {
        let wanted = node.tile.bundleID
        state.icons.icon(path: path, style: style) { [weak self, weak node] image in
            guard let self, let node, node.tile.bundleID == wanted else { return }
            // A slower, older style must not replace a newer one.
            if let wanted, state.style(for: wanted) != style { return }
            node.icon.setIcon(image)
        }
    }

    func showReadings() {
        var context = LiveContext(
            now: Date(), cpuHistory: state.readings.cpuHistory, isPlaying: isPlaying)
        let player = state.widgets.track?.player
        if let trash = nodes["trash"] { style(trash, theme: state.theme) }
        for node in order {
            guard let bundleID = node.tile.bundleID else { continue }
            let pid = node.tile.pid
            node.icon.show(
                memory: pid.flatMap { state.readings.memory[$0] },
                badge: pid.flatMap { state.readings.badges[$0] }, isRunning: pid != nil,
                heat: pid.flatMap { state.readings.heat[$0] },
                isAsleep: pid.map(state.readings.asleep.contains) == true,
                animates: state.settings.animates(bundleID))
            let isBusy = pid.map(state.readings.busy.contains) == true && state.settings.animates(bundleID)
            node.icon.setBusy(isBusy)
            context.isBusy = isBusy && !state.readings.isSavingPower && concealment.target == 0
            // Only the app that plays the music dances to it.
            context.isPlaying =
                isPlaying && concealment.target == 0 && pid != nil && (player ?? bundleID) == bundleID
            node.icon.special?.update(context)
        }
        updateAmbience()
    }

    /// Starts or stops the slow, repeating effects. They rest on battery and while the Dock is hidden.
    private func updateAmbience() {
        let settings = state.settings
        let isSeen = concealment.target == 0
        let mayMove = settings.animates && !TileLayer.reducesMotion && isSeen
        let mayRepeat = mayMove && !state.readings.isSavingPower
        let track = state.widgets.track
        let isPlaying = track?.isPlaying == true && state.running.contains { $0.bundleID == track?.player }
        let glows = settings.glowsWithMusic && isPlaying && isSeen
        musicGlow.show(glows ? state.widgets.accent ?? state.theme.fill : nil, pulses: mayRepeat)
        for node in order {
            guard let sky = node.sky else { continue }
            // On battery, pointing at the widget still brings it to life.
            let moves = settings.livingWeather && (mayRepeat || mayMove && hoveredID == node.tile.id)
            let motion = moves ? state.widgets.weather?.motion : nil
            sky.show(motion, color: motion == .snow ? state.theme.labelText : state.theme.fill)
        }
        drift.show(
            mayMove && isHovering ? state.vibe : nil,
            over: CGRect(
                x: bounds.midX - halfWidth.target, y: 0, width: halfWidth.target * 2, height: size * 2.3))
        updateAnimals(isAwake: mayMove && !ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    /// Keeps the chosen animals on the Dock, and tells them where the icons are and which ones doze or burn.
    private func updateAnimals(isAwake: Bool) {
        matchHerd(state.settings.herd.animals)
        guard !animals.isEmpty else { return }
        let spots = order.filter { $0 !== drag?.node && $0.tile.bundleID != nil }.map { node in
            let isBurning = node.tile.pid.flatMap { state.readings.heat[$0] } == .burning
            let isAsleep = node.tile.pid.map(state.readings.asleep.contains) == true
            return AnimalSpot(
                id: node.tile.id, x: node.x.target,
                mood: isBurning ? .burning : isAsleep ? .sleepy : .plain)
        }
        for animal in animals { animal.update(spots: spots, unit: size, isAwake: isAwake) }
        resume(onlyAnimals: true)
    }

    /// Adds and removes only what changed, so the others carry on with their day.
    private func matchHerd(_ wanted: [Animal]) {
        var missing = wanted
        animals.removeAll { animal in
            if let index = missing.firstIndex(of: animal.animal) {
                missing.remove(at: index)
                return false
            }
            animal.layer.removeFromSuperlayer()
            return true
        }
        for kind in missing {
            // The first free place, from the middle outwards.
            let x =
                [0.0, -1, 1, -2, 2].map { $0 * size * 2.4 }.first { x in
                    animals.allSatisfy { abs($0.mind.destination - x) > size }
                } ?? 0
            let new = DockAnimal(kind, x: x, unit: size)
            new.onMove = { [weak self] in self?.resume(onlyAnimals: true) }
            new.others = { [weak self, weak new] in
                self?.animals.filter { $0 !== new }.map(\.mind.destination) ?? []
            }
            canvas.layer?.addSublayer(new.layer)
            animals.append(new)
        }
    }

    /// Animals walk on the Dock's edge and ride up on icons that grow under it.
    private func placeAnimals(_ magnifier: Magnifier, shift: Double) {
        guard !animals.isEmpty else { return }
        let bar = barRect
        for animal in animals {
            let x = animal.mind.x
            let iconTop = bar.minY + size * (0.2 + magnifier.scale(at: x))
            // They stand on top of the Dock, so they have further to go before they are off the screen.
            let sink = concealment.value * animal.layer.frame.height
            animal.place(
                at: CGPoint(
                    x: bounds.midX + magnifier.position(of: x) + shift,
                    y: max(bar.maxY, iconTop) - 1 - sink))
            animal.layer.isHidden = concealment.value > 0.98
        }
    }

    /// A heavy app quit: steam rises from where its icon is.
    func relieve(_ bundleID: String, amount: String) {
        guard concealment.target == 0, let node = nodes["app:" + bundleID] else { return }
        let relief = Relief(size: size, text: "\(amount) freed", theme: state.theme)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        relief.layer.position = CGPoint(
            x: node.layer.position.x, y: node.layer.position.y + node.layer.frame.height)
        canvas.layer?.addSublayer(relief.layer)
        CATransaction.commit()
    }

    /// A new message arrived.
    func greet(_ bundleID: String) {
        guard state.settings.animates(bundleID) else { return }
        nodes["app:" + bundleID]?.icon.hop()
    }

    // MARK: Picture for sharing

    /// The backgrounds, in the same place as `drawTilesAtRest`.
    var restBoxes: [CGRect] {
        boxes.values.filter(\.isShown).map {
            CGRect(
                x: $0.left.target, y: 0, width: $0.right.target - $0.left.target, height: restSize.height)
        }
    }

    var restSize: CGSize { CGSize(width: halfWidth.target * 2, height: size * 1.36) }

    /// Draws every tile unmagnified, around x = 0 and up from y = 0.
    func drawTilesAtRest(in context: CGContext, scale: Double) {
        for node in order where node.tile.kind != .spacer {
            let isLine = node.tile.kind == .divider
            if isLine && splits { continue }
            let box = isLine ? CGRect(x: 0, y: 0, width: 1, height: size * 0.72) : node.layer.bounds
            context.saveGState()
            context.translateBy(x: node.x.target - box.width / 2, y: size * (isLine ? 0.3 : 0.2))
            if isLine {
                node.line.render(in: context)
            } else if case .widget(let kind) = node.tile.kind {
                var face = face(of: kind, for: node)
                face.isPublic = true
                let renderer = ImageRenderer(content: face)
                renderer.scale = scale
                if let image = renderer.cgImage { context.draw(image, in: box) }
            } else {
                node.icon.withoutBadge { node.layer.render(in: context) }
            }
            context.restoreGState()
        }
        for animal in animals { animal.drawAtRest(in: context, floor: restSize.height) }
    }

    func setPlaying(_ playing: Bool) {
        isPlaying = playing
        showReadings()
    }

    func launching(_ bundleID: String) {
        guard state.settings.animates(bundleID), let node = nodes["app:" + bundleID], node.tile.pid == nil
        else { return }
        node.icon.startLaunching()
        Task { [weak node] in
            // An app that never finishes opening should not hop forever.
            try? await Task.sleep(for: .seconds(10))
            node?.icon.stopLaunching()
        }
    }

    private func remove(_ node: Node) {
        node.layer.removeFromSuperlayer()
        node.line.removeFromSuperlayer()
    }

    // MARK: Resting layout, measured from the middle of the Dock

    private func width(_ tile: Tile) -> Double { tile.widthUnits * size * 1.16 }

    private func restCenters(widths: [Double]) -> [Double] {
        var edge = -widths.reduce(0, +) / 2
        return widths.map { width in
            defer { edge += width }
            return edge + width / 2
        }
    }

    private var openSlot: Int? { drag.map(\.slot) ?? incomingSlot }

    private func placeTargets() {
        var slots: [Node?] = order.filter { $0 !== drag?.node }
        if let slot = openSlot { slots.insert(nil, at: min(slot, slots.count)) }
        let widths = slots.map {
            $0.map { width($0.tile) } ?? drag.map { width($0.node.tile) } ?? size * 1.16
        }
        let pad = size * 0.12
        var edges: [TileGroup: (left: Double, right: Double)] = [:]
        for (index, center) in restCenters(widths: widths).enumerated() {
            let node = slots[index]
            node?.x.target = center
            guard let group = splits ? (node.map(\.tile.group) ?? openGroup) : .apps else { continue }
            let (left, right) = (center - widths[index] / 2 - pad, center + widths[index] / 2 + pad)
            edges[group] = (min(edges[group]?.left ?? left, left), max(edges[group]?.right ?? right, right))
        }
        halfWidth.target = widths.reduce(0, +) / 2 + pad
        for (group, box) in boxes {
            guard let edge = edges[group] else {
                if box.isShown { box.isShown = false }
                continue
            }
            (box.left.target, box.right.target) = (edge.left, edge.right)
            if !box.isShown {
                box.isShown = true
                box.left.jump(to: edge.left)
                box.right.jump(to: edge.right)
            }
        }
    }

    private var splits: Bool { state.settings.splitsBoxes }

    /// The box that opens up for what is being dragged.
    private var openGroup: TileGroup? {
        guard let drag else { return .apps }
        let target = pinGroup(of: drag.node)
        return drag.slot.map(slots(of: target, without: drag.node).contains) == true
            ? target : drag.node.tile.group
    }

    /// Where a tile goes when it is pinned.
    private func pinGroup(of node: Node) -> TileGroup { node.tile.group == .widgets ? .widgets : .apps }

    /// Places among the other tiles where something pinned to this group may land.
    private func slots(of group: TileGroup, without node: Node?) -> ClosedRange<Int> {
        guard splits else { return 0...pinnedCount(without: node) }
        let rest = order.filter { $0 !== node }
        if let first = rest.firstIndex(where: { $0.tile.group == group }) {
            return first...(first + rest.count { $0.tile.group == group })
        }
        let own = node?.tile.group == group ? order.firstIndex { $0 === node } ?? 0 : 0
        return own...own
    }

    /// The pinned items on either side of a place, within one group.
    private func neighbours(of slot: Int, in group: TileGroup, without node: Node?) -> (UUID?, UUID?) {
        let rest = order.filter { $0 !== node }
        func pinned(_ index: Int) -> UUID? {
            rest.indices.contains(index) && rest[index].tile.group == group ? rest[index].tile.pinnedID : nil
        }
        return (pinned(slot - 1), pinned(slot))
    }

    // MARK: Frames

    /// Redraws the Dock, and keeps drawing until everything has settled.
    private func wake() {
        wasStill = false
        resume(onlyAnimals: false)
    }

    private func resume(onlyAnimals: Bool) {
        guard let link else { return }
        // Strolling animals look smooth at 60, and cost half as much.
        let limit = onlyAnimals && isDockStill ? 60 : Float.infinity
        guard link.isPaused || lastFrame == nil || limit > drawingLimit else { return }
        drawingLimit = limit
        let isPaused = link.isPaused
        // Read each time: the window may have moved to a display with another refresh rate.
        let fastest = min(Float((window?.screen ?? NSScreen.main)?.maximumFramesPerSecond ?? 60), limit)
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: min(60, fastest), maximum: fastest, preferred: fastest)
        guard isPaused || lastFrame == nil else { return }
        lastFrame = nil
        link.isPaused = false
    }

    @objc private func frame(_ link: CADisplayLink) {
        let elapsed = lastFrame.map { min(link.targetTimestamp - $0, 1.0 / 20) } ?? link.duration
        let isFirst = lastFrame == nil
        lastFrame = link.targetTimestamp
        #if DEBUG
            let start = CACurrentMediaTime()
            defer { if !isFirst { frameStats.add(elapsed, work: CACurrentMediaTime() - start) } }
        #endif
        for animal in animals { animal.step(elapsed) }
        if isDockStill {
            // Only the animals are out walking, so leave the rest of the Dock alone.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            placeAnimals(magnifier, shift: shift)
            CATransaction.commit()
        }
        step(elapsed)
        if !isDockStill || !wasStill { draw() }
        wasStill = isDockStill
        // An animal may have walked under a resting pointer, or out from under it.
        if !animals.isEmpty { onAnimalsMoved() }
        guard wasStill, !animals.contains(where: \.isMoving) else { return }
        link.isPaused = true
        lastFrame = nil
    }

    private var isDockStill: Bool {
        hover.isSettled && pointer.isSettled && halfWidth.isSettled && boxes.values.allSatisfy(\.isSettled)
            && concealment.isSettled && drag == nil
            && nodes.values.allSatisfy(\.isSettled)
    }

    private func step(_ elapsed: Double) {
        // With Reduce Motion everything arrives at once.
        let seconds = TileLayer.reducesMotion ? 60 : elapsed
        hover.step(seconds)
        pointer.step(seconds)
        halfWidth.step(seconds)
        for box in boxes.values {
            box.left.step(seconds)
            box.right.step(seconds)
        }
        concealment.step(seconds)
        for (id, node) in nodes {
            node.step(seconds)
            if node.isLeaving && node.presence.isSettled {
                remove(node)
                nodes[id] = nil
            }
        }
    }

    private var magnifier: Magnifier {
        Magnifier(
            pointer: pointer.value, radius: magnificationRadius(iconSize: size),
            boost: (state.settings.magnification - 1) * hover.value)
    }

    private var barRect: CGRect {
        let magnifier = magnifier
        let left = magnifier.position(of: -halfWidth.value)
        let right = magnifier.position(of: halfWidth.value)
        return CGRect(
            x: bounds.midX + left, y: Self.margin - hiddenOffset, width: right - left, height: size * 1.36)
    }

    private var hiddenOffset: Double { concealment.value * (size * 1.36 + Self.margin + 4) }

    /// Keeps a magnified Dock on screen when it nearly fills the width.
    private var shift: Double {
        let bar = barRect
        if bar.minX < 6 { return 6 - bar.minX }
        if bar.maxX > bounds.width - 6 { return bounds.width - 6 - bar.maxX }
        return 0
    }

    private func magnifiedEdges(_ node: Node, _ magnifier: Magnifier) -> (left: Double, right: Double) {
        let half = width(node.tile) / 2
        return (magnifier.position(of: node.x.value - half), magnifier.position(of: node.x.value + half))
    }

    /// A wide widget grows only as much as the space it is given, so it never covers its neighbours.
    private func magnifiedScale(_ node: Node, _ magnifier: Magnifier) -> Double {
        guard node.widget != nil else { return magnifier.scale(at: node.x.value) }
        let edges = magnifiedEdges(node, magnifier)
        return (edges.right - edges.left) / width(node.tile)
    }

    private func magnifiedCenter(_ node: Node, _ magnifier: Magnifier) -> Double {
        guard node.widget != nil else { return magnifier.position(of: node.x.value) }
        let edges = magnifiedEdges(node, magnifier)
        return (edges.left + edges.right) / 2
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let magnifier = magnifier
        let shift = shift
        let rect = barRect.offsetBy(dx: shift, dy: 0)
        let radius = min(size * state.theme.corner, rect.height / 2)
        for box in boxes.values where box.isShown {
            let left = bounds.midX + magnifier.position(of: box.left.value) + shift
            let right = bounds.midX + magnifier.position(of: box.right.value) + shift
            let frame = CGRect(x: left, y: rect.minY, width: right - left, height: rect.height)
            box.bar.frame = frame
            box.scene.frame = CGRect(x: -left, y: 0, width: bounds.width, height: rect.height)
            box.vibe.frame = box.scene.frame
            box.bar.cornerRadius = radius
            box.glass.frame = frame
            box.glass.cornerRadius = radius
        }
        // The glow belongs to the box with the music in it.
        let hasMusic = splits && order.contains { $0.tile.kind == .widget(.music) }
        if let box = boxes[hasMusic ? .widgets : .apps], box.isShown {
            musicGlow.place(around: box.bar.frame, radius: radius)
        }
        let floor = rect.minY + size * 0.2
        for node in nodes.values {
            let isDragged = node === drag?.node
            let scale = isDragged ? 1.12 : magnifiedScale(node, magnifier)
            let x = isDragged ? node.x.value : magnifiedCenter(node, magnifier)
            let shown = max(node.presence.value, 0.001)
            if node.tile.kind == .divider {
                node.line.bounds = CGRect(x: 0, y: 0, width: 1, height: size * 0.72)
                node.line.position = CGPoint(x: bounds.midX + x + shift, y: floor + size * 0.46)
                node.line.opacity = splits ? 0 : Float(shown)
                continue
            }
            let layer = node.layer
            layer.position = CGPoint(x: bounds.midX + x + shift, y: floor + node.lift.value)
            let total = scale * shown * node.press.value
            layer.transform = CATransform3DMakeScale(total, total, 1)
            layer.opacity = Float(min(shown, 1)) * (isDragged && drag?.slot == nil ? 0.55 : 1)
            layer.zPosition = isDragged ? 50 : 0
        }
        placeAnimals(magnifier, shift: shift)
        if let hoveredID, let node = nodes[hoveredID], nameTag.layer.opacity > 0 {
            let top = floor + size * magnifiedScale(node, magnifier) + size * 0.12
            nameTag.layer.position = CGPoint(
                x: bounds.midX + magnifiedCenter(node, magnifier) + shift,
                y: top + nameTag.layer.bounds.height / 2)
        }
        CATransaction.commit()
    }

    // MARK: Pointer

    /// Where the Dock wants mouse events, in view coordinates. Everywhere else, clicks go to what is behind.
    var activeRect: CGRect {
        var rect = barRect.offsetBy(dx: shift, dy: 0)
        rect.size.height += isHovering ? size * (state.settings.magnification - 1) + 6 : 0
        // Reach the screen edge, so throwing the pointer down always lands on the Dock.
        rect.size.height += max(rect.minY, 0)
        rect.origin.y = min(rect.minY, 0)
        return rect
    }

    /// The animal drawn on top at this point.
    func animal(at point: CGPoint) -> DockAnimal? { animals.last { $0.contains(point) } }

    var isBusyWithMouse: Bool { pressed != nil || drag != nil }

    func pointerMoved(to point: CGPoint, isInside: Bool) {
        if isInside && drag == nil {
            let target = Double(point.x - bounds.midX - shift)
            if !isHovering {
                // Start under the pointer, so the bulge grows there instead of sliding in.
                pointer.jump(to: target)
            }
            pointer.target = target
            hover.target = 1
            setHovered(node(at: point, includingSpacers: state.isArranging)?.tile.id)
        } else {
            hover.target = 0
            setHovered(nil)
        }
        if isInside != isHovering {
            isHovering = isInside
            updateAmbience()
            wake()
        }
        lookTowards(point)
        if isInside { wake() }
    }

    private func lookTowards(_ point: CGPoint) {
        for node in order where node.icon.special?.followsPointer == true {
            let center = node.icon.layer.position
            let offset = CGPoint(x: point.x - center.x, y: point.y - center.y - size / 2)
            let distance = max(hypot(offset.x, offset.y), 1)
            // Nearby movement turns the eyes gently; far away they look right over.
            let reach = min(distance / (size * 2), 1) / distance
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.12)
            node.icon.special?.look(CGPoint(x: offset.x * reach, y: offset.y * reach))
            CATransaction.commit()
        }
    }

    private func setHovered(_ id: String?) {
        guard id != hoveredID else { return }
        hoveredID = id
        updateAmbience()
        updateOutlines()
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.12)
        if let id, let node = nodes[id],
            let name = node.tile.kind == .spacer ? "Spacer: drag or click" : name(of: node.tile)
        {
            CATransaction.setDisableActions(nameTag.layer.opacity == 0)
            nameTag.set(
                name, size: 12, color: state.theme.labelText, background: state.theme.labelBackground,
                lettering: state.theme.lettering)
            CATransaction.setDisableActions(false)
            nameTag.layer.opacity = 1
            if node.tile.bundleID.map(state.settings.animates) == true {
                node.icon.shine()
                node.icon.special?.greet()
            }
        } else {
            nameTag.layer.opacity = 0
        }
        CATransaction.commit()
    }

    private func node(at point: CGPoint, includingSpacers: Bool = false) -> Node? {
        let magnifier = magnifier
        return order.first { node in
            guard node.tile.kind != .divider, includingSpacers || node.tile.kind != .spacer else {
                return false
            }
            let edges = magnifiedEdges(node, magnifier)
            return edges.left <= point.x - bounds.midX - shift && point.x - bounds.midX - shift <= edges.right
        }
    }

    func conceal(_ hidden: Bool) {
        concealment.target = hidden ? 1 : 0
        updateAmbience()
        wake()
    }

    override func mouseMoved(with event: NSEvent) { forwardPointer(event) }
    override func mouseEntered(with event: NSEvent) { forwardPointer(event) }
    override func mouseExited(with event: NSEvent) { forwardPointer(event) }

    var onPointer: () -> Void = {}
    var onAnimalsMoved: () -> Void = {}
    private func forwardPointer(_ event: NSEvent) { onPointer() }

    // MARK: Clicking

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
        pressPoint = convert(event.locationInWindow, from: nil)
        if let animal = animal(at: pressPoint) { return animal.startle() }
        // Between an animal's place and the Dock there is nothing to press.
        guard activeRect.contains(pressPoint) else { return }
        // Outside the Layouts settings a spacer is only a gap.
        pressed = node(at: pressPoint, includingSpacers: state.isArranging)
        pressed?.press.target = 0.88
        wake()
    }

    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        pressed?.press.target = 1
        wake()
        if drag != nil { return finishDrag() }
        guard let pressed,
            node(at: convert(event.locationInWindow, from: nil), includingSpacers: true) === pressed
        else { return }
        if pressed.tile.kind == .spacer {
            // A gap has nothing to open, so a click offers what can be done with it.
            NSMenu.popUpContextMenu(makeMenu(for: pressed.tile), with: event, for: self)
            return
        }
        if case .widget(let kind) = pressed.tile.kind {
            let edges = magnifiedEdges(pressed, magnifier)
            let part = (pressPoint.x - bounds.midX - shift - edges.left) / (edges.right - edges.left)
            return state.widgets.click(kind, at: part)
        }
        open(pressed.tile)
    }

    private func open(_ tile: Tile) {
        switch tile.kind {
        case .app(let bundleID, let path, _):
            launching(bundleID)
            AppControl.open(path: path)
        case .folder(let path): NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case .trash:
            if let trash = try? FileManager.default.url(
                for: .trashDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
            {
                NSWorkspace.shared.open(trash)
            }
        // The middle opens the app. The ends hold buttons.
        case .widget(let kind): state.widgets.click(kind, at: 0.5)
        case .spacer, .divider: break
        }
    }

    private func name(of tile: Tile) -> String? {
        switch tile.kind {
        case .app(let bundleID, let path, _):
            state.running.first { $0.bundleID == bundleID }?.name ?? appName(path)
        case .folder(let path): FileManager.default.displayName(atPath: path)
        case .trash: "Trash"
        case .widget(let kind): WidgetFace.summary(kind, state.widgets)
        case .spacer, .divider: nil
        }
    }

    // MARK: Dragging tiles

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if drag == nil {
            guard let pressed, pressed.tile.kind != .trash,
                hypot(point.x - pressPoint.x, point.y - pressPoint.y) > 5
            else { return }
            pressed.press.target = 1
            drag = Drag(node: pressed, start: pressPoint, slot: nil)
            pressed.x.speed = 60
            setHovered(nil)
            hover.target = 0
            updateOutlines()
        }
        guard let node = drag?.node else { return }
        node.x.target = point.x - bounds.midX
        node.lift.target = max(point.y - Self.margin - size * 0.7, 0)
        // Worked out first, because it reads `drag` too.
        let slot = slot(for: node, at: point)
        drag?.slot = slot
        placeTargets()
        wake()
    }

    /// Tiles the user can arrange: everything pinned.
    private func pinnedCount(without node: Node?) -> Int {
        order.count { $0.tile.pinnedID != nil && $0 !== node }
    }

    private func slot(for node: Node, at point: CGPoint) -> Int? {
        guard point.y < barRect.maxY + size * 0.9 else {
            // Only pinned tiles can be pulled out; a running app keeps its place.
            return node.tile.pinnedID == nil ? order.firstIndex { $0 === node } : nil
        }
        let slot = slot(at: point, ignoring: node)
        let allowed = slots(of: pinGroup(of: node), without: node)
        if node.tile.pinnedID == nil && slot > allowed.upperBound { return order.firstIndex { $0 === node } }
        return min(max(slot, allowed.lowerBound), allowed.upperBound)
    }

    private func slot(at point: CGPoint, ignoring node: Node?) -> Int {
        let x = Double(point.x - bounds.midX)
        return order.filter { $0 !== node }.count { $0.x.target < x }
    }

    private func finishDrag() {
        guard let (node, slot) = drag.map({ ($0.node, $0.slot) }) else { return }
        let group = pinGroup(of: node)
        let allowed = slots(of: group, without: node)
        let (previous, next) = slot.map { neighbours(of: $0, in: group, without: node) } ?? (nil, nil)
        let splits = splits
        drag = nil
        node.x.speed = 18
        node.lift.target = 0
        switch (node.tile.kind, node.tile.pinnedID, slot) {
        case (_, let id?, let slot?):
            state.change {
                if splits {
                    $0.activeLayout.place(id, after: previous, before: next)
                } else {
                    $0.activeLayout.move(id, to: slot)
                }
            }
        case (_, let id?, nil): state.change { $0.activeLayout.unpin(id) }
        case (.app(let bundleID, let path, _), nil, let slot?) where allowed.contains(slot):
            let item = PinnedItem(.app(bundleID: bundleID, path: path))
            state.change {
                $0.activeLayout.pin(item, at: splits ? $0.activeLayout.items.count : slot)
                if splits { $0.activeLayout.place(item.id, after: previous, before: next) }
            }
        default: break
        }
        rebuild()
    }

    // MARK: Dropping files

    private func droppedFiles(_ info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    private func isOverTrash(_ info: NSDraggingInfo) -> Bool {
        node(at: convert(info.draggingLocation, from: nil))?.tile.kind == .trash
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let trash = isOverTrash(sender)
        let canPin = droppedFiles(sender).contains { AppleDockImport.pinnedItem(for: $0) != nil }
        let point = convert(sender.draggingLocation, from: nil)
        let allowed = slots(of: .apps, without: nil)
        incomingSlot =
            trash || !canPin
            ? nil : min(max(slot(at: point, ignoring: nil), allowed.lowerBound), allowed.upperBound)
        nodes["trash"]?.press.target = trash ? 1.18 : 1
        placeTargets()
        wake()
        return trash ? .delete : canPin ? .link : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { endIncomingDrag() }
    override func draggingEnded(_ sender: NSDraggingInfo) { endIncomingDrag() }

    private func endIncomingDrag() {
        incomingSlot = nil
        nodes["trash"]?.press.target = 1
        placeTargets()
        wake()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = droppedFiles(sender)
        if isOverTrash(sender) {
            NSWorkspace.shared.recycle(files) { _, error in
                if let error { Task { @MainActor in NSAlert(error: error).runModal() } }
            }
            return true
        }
        let slot = incomingSlot ?? slots(of: .apps, without: nil).upperBound
        let splits = splits
        let (before, next) = neighbours(of: slot, in: .apps, without: nil)
        let items = files.compactMap(AppleDockImport.pinnedItem)
        state.change { config in
            var previous = before
            for (offset, item) in items.enumerated() {
                config.activeLayout.pin(item, at: splits ? config.activeLayout.items.count : slot + offset)
                guard splits else { continue }
                // An app that was already pinned keeps its identity.
                let id =
                    config.activeLayout.items.first {
                        $0.bundleID != nil && $0.bundleID == item.bundleID
                    }?.id ?? item.id
                config.activeLayout.place(id, after: previous, before: next)
                previous = id
            }
        }
        return !items.isEmpty
    }

    // MARK: Menu

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let tile = animal(at: point) == nil ? node(at: point, includingSpacers: true)?.tile : nil
        let menu = makeMenu(for: tile)
        pressed?.press.target = 1
        pressed = nil
        wake()
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    #if DEBUG
        /// Pretends every app is busy or playing music, and says which icons came to life.
        func checkLiving(busy: Bool, playing: Bool) {
            for node in order {
                guard let id = node.tile.bundleID, let special = node.icon.special else { continue }
                print("living", id, type(of: special))
                var context = LiveContext(now: Date(), cpuHistory: [], isPlaying: playing)
                context.isBusy = busy
                special.update(context)
            }
        }
        func menuTitles(at point: CGPoint) -> [String] {
            makeMenu(for: node(at: point, includingSpacers: true)?.tile).items.map(\.title)
        }
    #endif

    private func makeMenu(for tile: Tile?) -> NSMenu {
        let menu = NSMenu()
        guard let tile else {
            menu.add("Tide Settings…") { [weak self] in self?.showSettings(nil) }
            return menu
        }
        let title = NSMenuItem(title: name(of: tile) ?? "Spacer", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        if let pid = tile.pid, let amount = state.readings.amounts[pid] {
            let memory = NSMenuItem(title: "Memory: \(amount)", action: nil, keyEquivalent: "")
            memory.isEnabled = false
            menu.addItem(memory)
        }
        menu.addItem(.separator())
        if case .widget(let kind) = tile.kind { addItems(for: kind, to: menu) }
        if tile.kind == .spacer, let id = tile.pinnedID { addSpacerItems(for: id, to: menu) }
        if tile.kind != .spacer && tile.kind != .widget(.timer) {
            menu.add("Open") { [weak self] in self?.open(tile) }
        }
        if case .app(let bundleID, let path, let pid) = tile.kind {
            menu.add("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            }
            menu.add("Customize Icon…") { [weak self] in self?.showSettings(bundleID) }
            if tile.pinnedID == nil {
                menu.add("Keep in Dock") { [weak self] in
                    self?.state.change {
                        let item = PinnedItem(.app(bundleID: bundleID, path: path))
                        $0.activeLayout.pin(item, at: $0.activeLayout.items.count)
                    }
                }
            }
            // Finder runs the desktop, so quitting it is not offered.
            if let pid, bundleID != "com.apple.finder", let app = NSRunningApplication(processIdentifier: pid)
            {
                menu.addItem(.separator())
                menu.add("Restart") { Task { await AppControl.restart(app) { AppControl.open(path: path) } } }
                menu.add("Quit") { app.terminate() }
            }
        }
        if let id = tile.pinnedID, tile.kind != .spacer {
            menu.addItem(.separator())
            menu.add("Remove from Dock") { [weak self] in self?.state.change { $0.activeLayout.unpin(id) } }
        }
        menu.addItem(.separator())
        menu.add("Share Your Dock…") { [weak self] in self?.showShareCard() }
        menu.add("Tide Settings…") { [weak self] in self?.showSettings(nil) }
        return menu
    }

    private func addSpacerItems(for id: UUID, to menu: NSMenu) {
        let (layout, splits) = (state.config.activeLayout, splits)
        if layout.canNudge(id, by: -1, splitsBoxes: splits) {
            menu.add("Move Left") { [weak self] in
                self?.state.change { $0.activeLayout.nudge(id, by: -1, splitsBoxes: splits) }
            }
        }
        if layout.canNudge(id, by: 1, splitsBoxes: splits) {
            menu.add("Move Right") { [weak self] in
                self?.state.change { $0.activeLayout.nudge(id, by: 1, splitsBoxes: splits) }
            }
        }
        menu.add("Remove Spacer") { [weak self] in self?.state.change { $0.activeLayout.unpin(id) } }
        if state.config.activeLayout.spacerCount > 1 {
            menu.add("Remove All Spacers") { [weak self] in
                self?.state.change { $0.activeLayout.removeSpacers() }
            }
        }
    }

    private func addItems(for kind: WidgetKind, to menu: NSMenu) {
        switch kind {
        case .timer:
            for minutes in WidgetSettings.timerChoices {
                let item = menu.add("\(minutes) Minutes") { [weak self] in
                    self?.state.change { $0.widgets.timerMinutes = minutes }
                }
                item.state = minutes == state.config.widgets.timerMinutes ? .on : .off
            }
            menu.add("Reset") { [weak self] in self?.state.widgets.resetTimer() }
        case .weather: menu.add("Choose City…") { [weak self] in self?.showWidgetSettings() }
        case .music:
            menu.add("Play or Pause") { [weak self] in self?.state.widgets.control(.playPause) }
            menu.add("Next Song") { [weak self] in self?.state.widgets.control(.next) }
        case .meeting:
            guard !state.widgets.invites.isEmpty else { return }
            menu.addItem(.sectionHeader(title: "Invites to answer in Calendar"))
            for invite in state.widgets.invites.prefix(5) {
                let date = friendlyDate(invite.start, hasTime: true, at: Date())
                menu.add("\(invite.title) · \(date)") { [weak self] in
                    self?.state.widgets.click(.meeting, at: 0.5)
                }
            }
            menu.addItem(.separator())
        case .reminders:
            guard !state.widgets.reminders.isEmpty else { return }
            menu.addItem(.sectionHeader(title: "Mark as Done"))
            for reminder in state.widgets.reminders.prefix(8) {
                menu.add("\(reminder.title) · \(WidgetFace.due(reminder))") { [weak self] in
                    self?.state.widgets.tick(reminder)
                }
            }
            menu.addItem(.separator())
        case .stats: break
        }
    }

    // MARK: Accessibility

    private func updateAccessibility() {
        let elements = order.compactMap { node -> NSAccessibilityElement? in
            guard let name = name(of: node.tile) else { return nil }
            let element = DockButton { [weak self] in self?.open(node.tile) }
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(name)
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(
                CGRect(
                    x: bounds.midX + node.x.target - size / 2, y: Self.margin + size * 0.2, width: size,
                    height: size))
            return element
        }
        setAccessibilityChildren(elements)
    }
}

private nonisolated final class DockButton: NSAccessibilityElement {
    private let press: @MainActor () -> Void

    init(press: @escaping @MainActor () -> Void) {
        self.press = press
        super.init()
    }

    override func accessibilityPerformPress() -> Bool {
        let press = press
        MainActor.assumeIsolated { press() }
        return true
    }
}

/// Counts late frames while the Dock moves.
struct FrameStats {
    private(set) var intervals: [Double] = []
    private(set) var work: [Double] = []

    mutating func add(_ interval: Double, work: Double) {
        guard intervals.count < 5000 else { return }
        intervals.append(interval)
        self.work.append(work)
    }

    var summary: String {
        guard !intervals.isEmpty else { return "no frames" }
        let sorted = intervals.sorted()
        let median = sorted[sorted.count / 2]
        let late = intervals.count { $0 > median * 1.5 }
        let busiest = work.sorted()[work.count * 95 / 100]
        return "\(intervals.count) frames, \(Int((1 / median).rounded())) per second, \(late) late, "
            + "95% drawn within \((busiest * 1e5).rounded() / 100) ms"
    }
}

/// A menu item that runs a closure.
private final class ClosureItem: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) {
        self.run = run
        super.init()
    }
    @objc func fire() { run() }
}

extension NSMenu {
    @discardableResult
    func add(_ title: String, _ run: @escaping () -> Void) -> NSMenuItem {
        let target = ClosureItem(run)
        let item = NSMenuItem(title: title, action: #selector(ClosureItem.fire), keyEquivalent: "")
        item.target = target
        // Menu items do not keep their target alive.
        item.representedObject = target
        addItem(item)
        return item
    }
}
