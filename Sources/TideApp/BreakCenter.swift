import AppKit
import SwiftUI
import TideCore

/// Watches the clock for breaks and shows a bubble above the Dock when one is due.
final class BreakCenter {
    private let state: AppState
    /// Where the bubble's bottom edge goes, in screen coordinates.
    private let anchor: () -> CGPoint
    private var clock = BreakClock()
    private var loop: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private(set) var panel: NSPanel?

    init(state: AppState, anchor: @escaping () -> CGPoint) {
        self.state = state
        self.anchor = anchor
    }

    /// Runs only while a break is turned on.
    func settingsChanged() {
        guard state.config.breaks.contains(where: \.isOn) else {
            loop?.cancel()
            loop = nil
            clock = BreakClock()
            return
        }
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(15), tolerance: .seconds(3))
            }
        }
    }

    private func tick() {
        let idle = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let due = clock.tick(state.config.breaks, now: WidgetCenter.clock, idle: idle)
        if !due.isEmpty { show(due) }
    }

    func show(_ breaks: [BreakReminder]) {
        close(animated: false)
        let view = BreakBubble(breaks: breaks, theme: state.theme) { [weak self] snoozes in
            guard let self else { return }
            if snoozes { clock.snooze(breaks, now: WidgetCenter.clock) }
            close(animated: true)
        }
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        // Stays out of full-screen spaces, so a film or a talk is never interrupted.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        let point = anchor()
        let frame = CGRect(x: point.x - size.width / 2, y: point.y, width: size.width, height: size.height)
        let rises = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrame(rises ? frame.offsetBy(dx: 0, dy: -14) : frame, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(frame, display: true)
        }
        self.panel = panel
        if state.config.breakSound { NSSound(named: "Tink")?.play() }
        // One that is ignored leaves by itself and comes back at its usual time.
        closing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(45))
            if !Task.isCancelled { self?.close(animated: true) }
        }
    }

    private func close(animated: Bool) {
        closing?.cancel()
        guard let panel else { return }
        self.panel = nil
        guard animated else { return panel.close() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            panel.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated { panel.close() }
        }
    }
}

private struct BreakBubble: View {
    let breaks: [BreakReminder]
    let theme: Theme
    /// True when the user wants it again in a few minutes.
    let answer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(breaks.map(\.emoji).joined()).font(.system(size: 30))
            VStack(alignment: .leading, spacing: 2) {
                Text(breaks.map(\.name).formatted(.list(type: .and))).font(.headline)
                Text("Time for a short break").font(.callout).opacity(0.75)
            }
            .fixedSize()
            button("Done", isMain: true) { answer(false) }
            button("In 5 min", isMain: false) { answer(true) }
        }
        .fontDesign(theme.lettering.design)
        .fixedSize()
        .foregroundStyle(theme.labelText.color)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(theme.labelBackground.color, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(theme.edge.color) }
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        .padding(20)
    }

    private func button(_ title: String, isMain: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.callout.bold())
                .foregroundStyle(isMain ? theme.labelBackground.color : theme.labelText.color)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(theme.labelText.color.opacity(isMain ? 1 : 0.14), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}
