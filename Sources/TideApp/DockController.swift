import AppKit
import TideCore
import TideSystem

/// Owns the Dock's window: where it sits, when it hides and when it takes the mouse.
final class DockController {
    let view: DockView
    private let state: AppState
    private let panel: NSPanel
    private var monitors: [Any] = []
    private var hiding: Task<Void, Never>?
    private(set) var isConcealed = false
    /// Over a full-screen app the Dock always hides, like Apple's.
    private(set) var isFullScreen = false
    private var hides: Bool { state.settings.autoHide || isFullScreen }
    private var spaceCheck: Task<Void, Never>?
    private var replacesAppleDock: Bool?

    init(state: AppState) {
        self.state = state
        view = DockView(state: state)
        panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // One above Apple's Dock, which macOS brings back during Mission Control.
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.contentView = view
        view.onPointer = { [weak self] in self?.pointerMoved() }
        view.onAnimalsMoved = { [weak self] in self?.takeMouse() }
    }

    func show() {
        place()
        panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.place() } }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.spaceChanged() } }
        isFullScreen = WindowReader.isMainScreenFull()
        // Watching the mouse this way needs no permission. Only its position is used.
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        let outside = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
        let inside = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        }
        monitors = [outside, inside].compactMap { $0 }
        settingsChanged()
    }

    func settingsChanged() {
        view.rebuild()
        place()
        if replacesAppleDock != state.settings.replaceAppleDock {
            replacesAppleDock = state.settings.replaceAppleDock
            // Apple's Dock restarts to pick up the change, and only then gives back or takes its space.
            Task { [weak self] in
                for _ in 0..<5 {
                    try? await Task.sleep(for: .seconds(1))
                    self?.place()
                }
            }
        }
        if hides { scheduleHiding() } else { setConcealed(false) }
    }

    /// Checked twice, because windows can still be sliding when macOS says the space has changed.
    private func spaceChanged() {
        spaceCheck?.cancel()
        spaceCheck = Task { [weak self] in
            for pause in [0, 0.7] {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled, let self else { return }
                let isFull = WindowReader.isMainScreenFull()
                guard isFull != isFullScreen || pause == 0 else { return }
                isFullScreen = isFull
                hiding?.cancel()
                hiding = nil
                if isFull { setConcealed(true) } else if !state.settings.autoHide { setConcealed(false) }
            }
        }
    }

    /// Just above the middle of the Dock.
    var bubblePoint: CGPoint {
        CGPoint(x: panel.frame.midX, y: panel.frame.minY + view.restSize.height + 4)
    }

    private func place() {
        guard let screen = NSScreen.screens.first else { return }
        let bottom = dockBottom(
            reserved: screen.visibleFrame.minY - screen.frame.minY,
            replacesAppleDock: state.settings.replaceAppleDock)
        let height = DockSettings.iconSizes.upperBound * DockSettings.magnifications.upperBound + 90
        let frame = CGRect(
            x: screen.frame.minX, y: screen.frame.minY + bottom,
            width: screen.frame.width,
            height: height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    #if DEBUG
        /// Stands in for the real mouse, in view coordinates.
        var pretendPointer: CGPoint? { didSet { pointerMoved() } }
        var takesMouse: Bool { !panel.ignoresMouseEvents }
        private var pointer: CGPoint {
            pretendPointer.map(panel.convertPoint(toScreen:)) ?? NSEvent.mouseLocation
        }
    #else
        private var pointer: CGPoint { NSEvent.mouseLocation }
    #endif

    private func pointerMoved() {
        let location = pointer
        let point = panel.convertPoint(fromScreen: location)
        let isOnAnimal = !isConcealed && view.animal(at: point) != nil
        // Reaching up for an animal on a magnified icon must not shrink the Dock and drop it.
        let isInside = !isConcealed && (view.activeRect.contains(point) || view.isHovering && isOnAnimal)
        takeMouse()
        view.pointerMoved(to: point, isInside: isInside)
        guard hides else { return }
        let screen = NSScreen.screens.first?.frame ?? .zero
        let isAtEdge =
            screen.contains(CGPoint(x: location.x, y: location.y + 1)) && location.y <= screen.minY + 2
        if isInside || isOnAnimal || view.isBusyWithMouse {
            hiding?.cancel()
            hiding = nil
        } else if isAtEdge && isConcealed {
            setConcealed(false)
            scheduleHiding(after: 1.2)
        } else if !isConcealed && hiding == nil {
            scheduleHiding()
        }
    }

    /// Takes clicks on the Dock and its animals, and leaves all others to what is behind.
    private func takeMouse() {
        guard !view.isBusyWithMouse else { return }
        let point = panel.convertPoint(fromScreen: pointer)
        let wants = !isConcealed && (view.activeRect.contains(point) || view.animal(at: point) != nil)
        if panel.ignoresMouseEvents == wants { panel.ignoresMouseEvents = !wants }
    }

    private func scheduleHiding(after seconds: Double = 0.45) {
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            hiding = nil
            if hides && !view.isBusyWithMouse && !view.isHovering { setConcealed(true) }
        }
    }

    private func setConcealed(_ concealed: Bool) {
        guard concealed != isConcealed else { return }
        isConcealed = concealed
        if concealed { panel.ignoresMouseEvents = true }
        view.conceal(concealed)
        state.isDockHidden = concealed
    }
}
