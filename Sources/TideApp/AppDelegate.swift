import AppKit
import SwiftUI
import TideCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var dock: DockController!
    private var state: AppState!
    private(set) var breaks: BreakCenter!
    let navigation = SettingsNavigation()
    private var settingsWindow: NSWindow?
    private var themeWindow: NSWindow?
    private var shareWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let folder = ProcessInfo.processInfo.environment["TIDE_HOME"].map { URL(fileURLWithPath: $0) }
        state = AppState(folder: folder ?? URL.applicationSupportDirectory.appending(path: "Tide"))
        dock = DockController(state: state)
        breaks = BreakCenter(state: state) { [weak dock] in dock?.bubblePoint ?? .zero }
        state.onDockChange = { [weak dock, weak breaks] in
            dock?.settingsChanged()
            breaks?.settingsChanged()
        }
        navigation.testBreak = { [weak breaks] in breaks?.show($0) }
        state.onReadings = { [weak dock] in dock?.view.showReadings() }
        state.widgets.onChange = { [weak dock] in dock?.view.redraw($0) }
        state.onRelief = { [weak dock] in dock?.view.relieve($0, amount: $1) }
        state.onUnread = { [weak dock] in dock?.view.greet($0) }
        dock.view.showShareCard = { [weak self] in self?.showShareCard() }
        navigation.share = { [weak self] in self?.showShareCard() }
        state.onLaunch = { [weak dock] in dock?.view.launching($0) }
        dock.view.showSettings = { [weak self] in self?.showSettings(icon: $0) }
        dock.view.showWidgetSettings = { [weak self] in
            self?.navigation.pane = .widgets
            self?.showSettings()
        }
        NSApp.mainMenu = makeMainMenu()
        makeStatusItem()
        watchSpotify()
        state.start()
        dock.show()
        breaks.settingsChanged()
        #if DEBUG
            if ProcessInfo.processInfo.environment["TIDE_SCRIPT"] != nil {
                return DebugDriver(state: state, dock: dock, app: self).run()
            }
        #endif
        if state.needsThemeChoice { showThemeChooser() }
    }

    func applicationWillTerminate(_ notification: Notification) { state?.stop() }

    /// Opening Tide again from Finder shows its settings, since it has no icon of its own.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // The Dock itself can count as a visible window, so that flag says nothing useful here.
        showSettings()
        return false
    }

    /// Spotify announces when it plays and pauses. Nothing else about it is read.
    private func watchSpotify() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main
        ) { [weak self] note in
            let isPlaying = note.userInfo?["Player State"] as? String == "Playing"
            MainActor.assumeIsolated { self?.dock.view.setPlaying(isPlaying) }
        }
    }

    // MARK: Windows

    func showSettings(icon bundleID: String? = nil) {
        if let bundleID {
            navigation.pane = .icons
            navigation.bundleID = bundleID
        }
        let window =
            settingsWindow
            ?? makeWindow(
                "Tide Settings", SettingsView(state: state, navigation: navigation),
                size: CGSize(width: 860, height: 600))
        window.delegate = self
        settingsWindow = window
        state.isArranging = navigation.pane == .layouts
        present(window)
    }

    func showThemeChooser() {
        let view = ThemeChooser(state: state) { [weak self] in self?.themeWindow?.close() }
        let window = makeWindow("Welcome to Tide", view, size: nil)
        window.delegate = self
        themeWindow = window
        present(window)
    }

    func showShareCard() {
        guard let image = dock.view.shareCard() else { return }
        shareWindow?.close()
        let window = makeWindow("Share Your Dock", ShareCardView(image: image), size: nil)
        shareWindow = window
        present(window)
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow !== settingsWindow else {
            state.isArranging = false
            return
        }
        // Closing the chooser counts as keeping what is shown.
        state.change { $0.hasChosenTheme = true }
        themeWindow = nil
    }

    private func makeWindow(_ title: String, _ view: some View, size: CGSize?) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.isReleasedWhenClosed = false
        window.styleMask =
            size == nil ? [.titled, .closable] : [.titled, .closable, .resizable, .miniaturizable]
        if let size { window.setContentSize(size) }
        window.center()
        return window
    }

    private func present(_ window: NSWindow) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Menus

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Tide")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for layout in state.config.layouts {
            let item = menu.add(layout.name) { [weak self] in self?.state.change { $0.activate(layout.id) } }
            item.state = layout.id == state.config.activeLayoutID ? .on : .off
            if let digit = layout.shortcutDigit {
                item.keyEquivalent = String(digit)
                item.keyEquivalentModifierMask = [.control, .option]
            }
        }
        menu.addItem(.separator())
        menu.add("Share Your Dock…") { [weak self] in self?.showShareCard() }
        menu.add("Settings…") { [weak self] in self?.showSettings() }.keyEquivalent = ","
        menu.add("Quit Tide") { NSApp.terminate(nil) }.keyEquivalent = "q"
    }

    /// Not visible in a menu bar app, but it is what makes ⌘C, ⌘V and ⌘W work in the settings window.
    private func makeMainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let main = NSMenu()
        for submenu in [NSMenu(title: "Tide"), edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }
}
