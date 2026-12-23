#if DEBUG
    import AppKit
    import TideCore

    /// Drives the Dock from a script for checks. Compiled out of release builds.
    ///
    /// Reads commands from the file named by TIDE_SCRIPT, one per line, and prints results.
    final class DebugDriver {
        private let state: AppState
        private let dock: DockController
        private let app: AppDelegate
        private var view: DockView { dock.view }

        init(state: AppState, dock: DockController, app: AppDelegate) {
            self.app = app
            self.state = state
            self.dock = dock
        }

        func run() {
            guard let path = ProcessInfo.processInfo.environment["TIDE_SCRIPT"],
                let script = try? String(contentsOfFile: path, encoding: .utf8)
            else { return }
            Task {
                for line in script.split(separator: "\n") {
                    let words = line.split(separator: " ").map(String.init)
                    await perform(words[0], Array(words.dropFirst()))
                }
                print("done")
                fflush(stdout)
                NSApp.terminate(nil)
            }
        }

        private func perform(_ command: String, _ words: [String]) async {
            let numbers = words.compactMap(Double.init)
            switch command {
            case "wait": try? await Task.sleep(for: .seconds(numbers[0]))
            case "hover": view.pointerMoved(to: point(numbers[0]), isInside: true)
            case "sweep":
                // One pass over the Dock, with the pointer reported 120 times a second.
                for step in 0...Int(numbers[0] * 120) {
                    let part = Double(step) / (numbers[0] * 120)
                    view.pointerMoved(to: point(0.5 + 0.45 * sin(part * 4 * .pi)), isInside: true)
                    try? await Task.sleep(for: .microseconds(8333))
                }
            case "leave": view.pointerMoved(to: CGPoint(x: 0, y: 500), isInside: false)
            case "drag":
                send(.leftMouseDown, point(numbers[0]))
                let (start, end) = (point(numbers[0]), CGPoint(x: point(numbers[1]).x, y: numbers[2]))
                for step in 1...30 {
                    let part = Double(step) / 30
                    send(
                        .leftMouseDragged,
                        CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part))
                    try? await Task.sleep(for: .milliseconds(10))
                }
            case "drop": send(.leftMouseUp, CGPoint(x: point(numbers[0]).x, y: numbers[1]))
            case "launch": view.launching(words[0])
            case "limit": state.change { $0.settings.heavyLimit = numbers[0] }
            case "theme": state.change { $0.theme = ThemeID(rawValue: words[0])! }
            case "autohide": state.change { $0.settings.autoHide = words[0] == "on" }
            case "conceal": view.conceal(words[0] == "on")
            case "playing": view.setPlaying(words[0] == "on")
            case "items": print("items", state.tiles.map(\.id))
            case "readings": print("readings", state.readings)
            case "frames":
                print("frames", view.frameStats.summary)
                view.resetFrameStats()
            case "settings":
                state.change { $0.hasChosenTheme = true }
                app.showSettings(icon: words.first)
            case "pane": app.navigation.pane = SettingsNavigation.Pane.allCases[Int(numbers[0])]
            case "time":
                // How long a click on a layout or theme blocks before the Dock starts to move.
                let start = CACurrentMediaTime()
                await perform(words[0], Array(words.dropFirst()))
                print("time", words, "\(((CACurrentMediaTime() - start) * 1e4).rounded() / 10) ms")
            case "image":
                do { try state.setImage(URL(fileURLWithPath: words[1]), for: words[0]) } catch {
                    print(error)
                }
            case "tint":
                state.setStyle(words[0]) { $0.tint = RGBA(hex: 0xFF2D7A) }
            case "restore": state.restoreIcons([words[0]])
            case "widget":
                let kind = WidgetKind(rawValue: words[0])!
                state.change { $0.activeLayout.pin(PinnedItem(.widget(kind: kind)), at: 3) }
            case "pretend":
                state.widgets.pretend(WidgetKind(rawValue: words[0])!, code: Int(numbers.first ?? 61))
            case "relief": view.relieve(words[0], amount: "3.6 GB")
            case "hop": view.greet(words[0])
            case "night":
                state.change { $0.nightTheme = ThemeID(rawValue: words[0]) }
                state.pretendDate = Calendar.current.date(bySettingHour: 23, minute: 0, second: 0, of: Date())
                state.updateNight()
            case "date":
                state.pretendDate = try? Date(words[0], strategy: .iso8601)
                state.updateNight()
            case "material": state.setStyle(words[0]) { $0.material = Material(rawValue: words[1]) }
            case "art": state.setStyle(words[0]) { $0.art = ArtStyle(rawValue: words[1]) }
            case "roam": for animal in view.animals { animal.decideNow() }
            case "nap":
                for _ in 0..<12 where view.animals.contains(where: { $0.mind.act != .nap }) {
                    for animal in view.animals where animal.mind.act != .nap { animal.decideNow() }
                    while view.animals.contains(where: \.isMoving) {
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                }
            case "herd": state.change { $0.settings.herd = Herd(words.compactMap(Animal.init)) }
            case "animals":
                print("animals", view.animals.map { "\($0.animal) \($0.mind.act) at \(Int($0.mind.x))" })
            case "mark": try? "".write(toFile: words[0], atomically: true, encoding: .utf8)
            case "border": state.change { $0.settings.showsBorder = words[0] == "on" }
            case "windowid":
                print("window", view.window?.windowNumber ?? 0)
                fflush(stdout)
            case "menu": print("menu", view.menuTitles(at: point(numbers[0])))
            case "animate": state.change { $0.settings.animates = words[0] == "on" }
            case "state":
                print("full screen:", dock.isFullScreen, "hidden:", dock.isConcealed, "bar:", view.activeRect)
                fflush(stdout)
            case "pointer": dock.pretendPointer = CGPoint(x: numbers[0], y: numbers[1])
            case "vibe": state.change { $0.settings.vibe = Vibe(rawValue: words[0])! }
            case "shrink":
                NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.resizable) }?
                    .setContentSize(CGSize(width: numbers[0], height: numbers[1]))
            case "pinned":
                print(
                    "pinned", state.config.activeLayout.items.count, "saved", state.config.theme,
                    state.settings.vibe)
            case "takes": print("takes mouse", dock.takesMouse)
            case "poke":
                let frame = view.animals[Int(numbers[0])].layer.frame
                let point = CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.3)
                dock.pretendPointer = CGPoint(x: point.x, y: point.y + 200)
                let above = dock.takesMouse
                dock.pretendPointer = point
                print("takes mouse above:", above, "on animal:", dock.takesMouse, "hovers:", view.isHovering)
                send(.leftMouseDown, point)
                send(.leftMouseUp, point)
            case "clickpart": state.widgets.click(WidgetKind(rawValue: words[0])!, at: numbers[0])
            case "split": state.change { $0.settings.splitsBoxes = words[0] == "on" }
            case "dockart": state.change { $0.art = ArtStyle(rawValue: words[0]) }
            case "fallasleep": state.pretendAsleep = Set(words)
            case "heat": state.pretendHeat[words[0]] = Heat(rawValue: Int(numbers[0]))
            case "share":
                guard let image = view.shareCard() else { return print("no card") }
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: words[0]))
            case "sharewindow": app.showShareCard()
            case "city":
                state.change {
                    $0.widgets.city = City(name: "London", region: "", latitude: 51.5, longitude: -0.12)
                }
            case "click": state.widgets.click(WidgetKind(rawValue: words[0])!, at: numbers[0])
            case "minutes": state.change { $0.widgets.timerMinutes = Int(numbers[0]) }
            case "reopen": _ = app.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
            case "chooser": app.showThemeChooser()
            case "layouts":
                state.change { $0.activate($0.addLayout(named: "Work", copying: $0.activeLayout).id) }
            case "tidy":
                state.change {
                    $0.applyTidy(
                        TidyPreview(
                            items: $0.activeLayout.items, splitsBoxes: $0.settings.splitsBoxes
                        ).items)
                }
            case "untidy": state.change { $0.undoTidy() }
            case "pin":
                for id in words {
                    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
                        continue
                    }
                    state.change {
                        $0.activeLayout.pin(PinnedItem(.app(bundleID: id, path: url.path)), at: 0)
                    }
                }
            case "still": state.change { $0.settings.stillIcons = Set(words) }
            case "living": view.checkLiving(busy: words.contains("busy"), playing: words.contains("playing"))
            case "first": state.change { $0.activate($0.layouts[0].id) }
            case "size": state.change { $0.settings.iconSize = numbers[0] }
            case "replace": state.change { $0.settings.replaceAppleDock = words[0] == "on" }
            case "spacer": state.change { $0.activeLayout.pin(PinnedItem(.spacer), at: 2) }
            case "window": snapshotWindow(words[0])
            case "break": app.breaks.show(Array(state.config.breaks.prefix(Int(numbers[0]))))
            case "bubble":
                print("bubble", app.breaks.panel?.frame ?? "none")
                app.breaks.panel?.contentView.map { capture($0, words[0]) }
            case "snap": snapshot(words[0])
            default: print("unknown command", command)
            }
        }

        private func point(_ part: Double) -> CGPoint {
            let rect = view.activeRect
            return CGPoint(x: rect.minX + rect.width * part, y: 40)
        }

        private func send(_ type: NSEvent.EventType, _ point: CGPoint) {
            guard
                let event = NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1,
                    pressure: 1)
            else { return }
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            default: view.mouseUp(with: event)
            }
        }

        /// Draws the frontmost ordinary window.
        private func snapshotWindow(_ path: String) {
            guard
                let content = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) })?
                    .contentView?.superview
            else { return print("no window", NSApp.windows.map { "\($0.title) \($0.isVisible)" }) }
            capture(content, path)
        }

        private func capture(_ content: NSView, _ path: String) {
            guard let image = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
            content.cacheDisplay(in: content.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }

        /// Draws what is on screen this moment. The glass itself is missing, because only macOS can draw it.
        private func snapshot(_ path: String) {
            let size = view.bounds.size
            guard let layer = view.layer?.presentation() ?? view.layer,
                let context = CGContext(
                    data: nil, width: Int(size.width * 2), height: 480, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            context.setFillColor(CGColor(srgbRed: 0.35, green: 0.5, blue: 0.62, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
            context.scaleBy(x: 2, y: 2)
            layer.render(in: context)
            guard let image = context.makeImage() else { return }
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            try? data?.write(to: URL(fileURLWithPath: path))
        }
    }
#endif
