import SwiftUI
import TideCore
import TideSystem
import UniformTypeIdentifiers

extension RGBA {
    var color: Color { Color(nsColor: nsColor) }

    init(_ color: Color) {
        let value = NSColor(color).usingColorSpace(.sRGB) ?? .gray
        self.init(value.redComponent, value.greenComponent, value.blueComponent, value.alphaComponent)
    }
}

/// Which pane is open, so the Dock's menu can jump straight to an icon.
@Observable
final class SettingsNavigation {
    enum Pane: String, CaseIterable, Identifiable {
        case dock = "Dock"
        case themes = "Themes"
        case vibes = "Vibes"
        case widgets = "Widgets"
        case breaks = "Breaks"
        case icons = "Icons"
        case live = "Memory & Motion"
        case layouts = "Layouts"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .dock: "dock.rectangle"
            case .themes: "paintpalette"
            case .vibes: "leaf"
            case .widgets: "square.grid.2x2"
            case .breaks: "cup.and.saucer"
            case .icons: "app.dashed"
            case .live: "memorychip"
            case .layouts: "square.stack"
            }
        }
    }

    var pane = Pane.dock
    var bundleID: String?
    @ObservationIgnored var share: () -> Void = {}
    @ObservationIgnored var testBreak: ([BreakReminder]) -> Void = { _ in }
}

struct SettingsView: View {
    let state: AppState
    @Bindable var navigation: SettingsNavigation

    var body: some View {
        NavigationSplitView {
            List(SettingsNavigation.Pane.allCases, selection: Binding($navigation.pane)) { pane in
                Label(pane.rawValue, systemImage: pane.symbol).tag(pane)
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            Group {
                switch navigation.pane {
                case .dock: DockPane(state: state)
                case .themes: ThemesPane(state: state, share: navigation.share)
                case .vibes: VibesPane(state: state)
                case .widgets: WidgetsPane(state: state)
                case .breaks: BreaksPane(state: state, test: navigation.testBreak)
                case .icons: IconsPane(state: state, selection: $navigation.bundleID)
                case .live: LivePane(state: state)
                case .layouts: LayoutsPane(state: state)
                }
            }
            .navigationTitle(navigation.pane.rawValue)
        }
        .frame(minWidth: 780, minHeight: 540)
    }
}

extension Binding {
    /// List selections are optional; a click on empty space keeps the current pane.
    init<Wrapped>(_ source: Binding<Wrapped>) where Value == Wrapped? {
        self.init(get: { source.wrappedValue }, set: { if let new = $0 { source.wrappedValue = new } })
    }
}

extension AppState {
    fileprivate var nightTheme: Binding<ThemeID?> {
        Binding(get: { self.config.nightTheme }, set: { new in self.change { $0.nightTheme = new } })
    }

    func binding<Value>(_ path: WritableKeyPath<DockSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: path] },
            set: { new in self.change { $0.settings[keyPath: path] = new } })
    }
}

// MARK: Dock

private struct DockPane: View {
    let state: AppState

    var body: some View {
        Form {
            Section("Size") {
                LabeledContent("Icon size") {
                    Slider(value: state.binding(\.iconSize), in: DockSettings.iconSizes)
                }
                LabeledContent("Magnification") {
                    Slider(value: state.binding(\.magnification), in: DockSettings.magnifications)
                }
            }
            Section("Behaviour") {
                LoginToggle()
                Toggle(
                    "Hide the Dock until the pointer reaches the bottom edge", isOn: state.binding(\.autoHide)
                )
                Toggle("Show unread counts", isOn: state.binding(\.showsBadges))
                Toggle(
                    "Separate boxes for apps, widgets, open apps and Trash",
                    isOn: state.binding(\.splitsBoxes))
                Toggle("Show the border around the Dock", isOn: state.binding(\.showsBorder))
            }
            Section {
                Toggle("Replace Apple's Dock", isOn: state.binding(\.replaceAppleDock))
            } footer: {
                Text(
                    "Hides Apple's Dock while Tide runs, and restores your settings when Tide quits or crashes. Windows can sit behind Tide, because macOS only reserves space for its own Dock."
                )
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Themes

struct ThemeGrid: View {
    let state: AppState
    private static let scenes = Dictionary(
        uniqueKeysWithValues: ThemeID.allCases.compactMap { id in
            ThemeScene.image(id, size: CGSize(width: 200, height: 56)).map { (id, $0) }
        })
    private let apps = ["Notes", "Mail", "Music", "Photos"].map { "/System/Applications/\($0).app" }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
            ForEach(Theme.all, id: \.id) { theme in
                Button {
                    state.pickTheme(theme.id)
                } label: {
                    card(theme)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(theme.name). \(theme.mood)")
                .accessibilityAddTraits(state.theme.id == theme.id ? .isSelected : [])
            }
        }
    }

    private func card(_ theme: Theme) -> some View {
        let isChosen = state.theme.id == theme.id
        return VStack(alignment: .leading, spacing: 8) {
            ZStack {
                LinearGradient(
                    colors: [RGBA(hex: 0x3E6C8F).color, RGBA(hex: 0xD98E6A).color], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
                HStack(spacing: 6) {
                    ForEach(apps, id: \.self) { path in
                        VStack(spacing: 2) {
                            IconImage(
                                icons: state.icons, path: path,
                                style: .resolved(custom: nil, themeMaterial: theme.material)
                            )
                            .frame(width: 36, height: 36)
                            Circle().fill(theme.indicator.color).frame(width: 3, height: 3)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background {
                    theme.background.color
                    if let scene = Self.scenes[theme.id] { Image(decorative: scene, scale: 2) }
                }
                .clipShape(.rect(cornerRadius: min(36 * theme.corner, 27)))
                .overlay {
                    RoundedRectangle(cornerRadius: min(36 * theme.corner, 27)).stroke(theme.edge.color)
                }
            }
            .frame(height: 96)
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: isChosen ? 3 : 0)
            }
            Text(theme.name).font(.system(.headline, design: theme.lettering.design))
            Text(theme.mood).font(.callout).foregroundStyle(.secondary)
        }
        .contentShape(.rect)
    }
}

private struct ThemesPane: View {
    let state: AppState
    let share: () -> Void

    private func artButton(_ art: ArtStyle?) -> some View {
        let isChosen = state.config.art == art
        var style = IconStyle()
        style.art = art
        return Button {
            state.change { $0.art = art }
        } label: {
            VStack(spacing: 4) {
                IconImage(icons: state.icons, path: "/System/Applications/Photos.app", style: style)
                    .frame(width: 60, height: 60)
                Text(art?.name ?? "Normal").font(.callout)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isChosen ? Color.accentColor.opacity(0.22) : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var nightNote: String {
        if let city = state.config.widgets.city { return "Changes at sunset and sunrise in \(city.name)." }
        return "Changes at 7 pm and 7 am. Choose a city under Widgets to follow the real sunset."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ThemeGrid(state: state)
                Divider()
                Text("Draw every icon as").font(.headline)
                HStack {
                    ForEach([nil] + ArtStyle.allCases, id: \.self) { artButton($0) }
                }
                Text("Icons you style yourself always keep their own look.").foregroundStyle(.secondary)
                Divider()
                Picker("At night, switch to", selection: state.nightTheme) {
                    Text("No change").tag(ThemeID?.none)
                    ForEach(Theme.all, id: \.id) { Text($0.name).tag(ThemeID?.some($0.id)) }
                }
                .fixedSize()
                Text(nightNote).foregroundStyle(.secondary)
                Divider()
                Button("Share Your Dock…", action: share)
            }
            .padding(20)
        }
    }
}

private struct VibesPane: View {
    let state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("A vibe goes on top of any theme. Point at the Dock to see it come alive.")
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 16)], spacing: 16) {
                    ForEach(Vibe.allCases, id: \.self) { VibeCard(state: state, vibe: $0) }
                }
                Text(
                    "By season shows snow in winter, then spring, summer and autumn. South of the equator it follows your weather city."
                )
                .foregroundStyle(.secondary)
            }
            .padding(20)
        }
    }
}

private struct VibeCard: View {
    let state: AppState
    let vibe: Vibe
    @State private var scene: CGImage?
    @State private var topping: CGImage?
    private let path = "/System/Applications/Photos.app"

    var body: some View {
        let isChosen = state.settings.vibe == vibe
        Button {
            state.change { $0.settings.vibe = vibe }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    LinearGradient(
                        colors: [RGBA(hex: 0x3E6C8F).color, RGBA(hex: 0x8FB3C9).color], startPoint: .top,
                        endPoint: .bottom
                    )
                    // An overlay takes the card's size instead of stretching it.
                    .overlay(alignment: .bottom) {
                        if let scene { Image(decorative: scene, scale: 2) }
                    }
                    IconImage(icons: state.icons, path: path, style: IconStyle()).frame(width: 54, height: 54)
                    if let topping {
                        Image(decorative: topping, scale: 1).resizable().frame(width: 54, height: 54)
                    }
                }
                .frame(height: 88)
                .clipShape(.rect(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: isChosen ? 3 : 0)
                }
                Text(vibe.name).font(.callout)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .onAppear {
            guard let drawn = vibe.drawn(on: Date(), latitude: state.config.widgets.city?.latitude) else {
                return
            }
            scene = VibeScene.image(drawn, size: CGSize(width: 320, height: 74))
            state.icons.icon(path: path, style: IconStyle()) { image in
                topping = IconRenderer.topping(drawn, on: image)
            }
        }
    }
}

struct ThemeChooser: View {
    let state: AppState
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Choose a look for your Dock").font(.title.bold())
            Text("Your Dock changes as you click. You can switch any time in Settings.")
                .foregroundStyle(.secondary)
            ScrollView { ThemeGrid(state: state).padding(4) }.frame(height: 470)
            HStack {
                Spacer()
                Button("Use \(state.theme.name)", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 780)
    }
}

// MARK: Icons

struct IconImage: View {
    let icons: IconCache
    let path: String
    let style: IconStyle
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
            }
        }
        .onChange(of: Key(path: path, style: style), initial: true) { _, new in
            icons.icon(path: path, style: style) { result in
                if new == Key(path: path, style: style) { image = result }
            }
        }
    }

    private struct Key: Equatable {
        let path: String
        let style: IconStyle
    }
}

private struct AppEntry: Identifiable, Hashable {
    let id: String
    let path: String
    var name: String { appName(path) }
}

func appName(_ path: String) -> String {
    FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
}

extension AppState {
    /// Every app the Dock has shown a reason to style: pinned, running or already styled.
    fileprivate var knownApps: [AppEntry] {
        var paths: [String: String] = [:]
        for case .app(let id, let path) in config.layouts.flatMap(\.items).map(\.kind) { paths[id] = path }
        for app in running { paths[app.bundleID] = app.path }
        for id in config.styles.keys where paths[id] == nil {
            paths[id] = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path
        }
        return paths.map { AppEntry(id: $0.key, path: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

private struct IconsPane: View {
    let state: AppState
    @Binding var selection: String?
    @State private var confirmsRestoreAll = false

    var body: some View {
        let apps = state.knownApps
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(apps, selection: $selection) { app in
                    HStack {
                        IconImage(icons: state.icons, path: app.path, style: state.style(for: app.id))
                            .frame(width: 26, height: 26)
                        Text(app.name)
                        Spacer()
                        if state.config.styles[app.id] != nil {
                            Image(systemName: "paintbrush.fill").foregroundStyle(.secondary)
                                .accessibilityLabel("Customised")
                        }
                    }
                }
                Divider()
                HStack {
                    Button("Other App…", action: chooseApp)
                    Spacer()
                    Button("Restore All…") { confirmsRestoreAll = true }
                        .disabled(state.config.styles.isEmpty)
                }
                .padding(10)
            }
            .frame(width: 230)
            Divider()
            if let app = apps.first(where: { $0.id == selection }) {
                IconEditor(state: state, app: app).id(app.id)
            } else {
                ContentUnavailableView(
                    "Choose an app", systemImage: "app.dashed",
                    description: Text("Change its picture, colours or material."))
            }
        }
        .confirmationDialog("Restore every icon?", isPresented: $confirmsRestoreAll) {
            Button("Restore All Icons", role: .destructive) {
                state.restoreIcons(Array(state.config.styles.keys))
            }
        } message: {
            Text("This removes all your custom pictures, colours and materials.")
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let id = panel.url.flatMap(Bundle.init(url:))?.bundleIdentifier else {
            return
        }
        // A neutral style is not saved, so mark the app with its theme look until it is edited.
        if !state.knownApps.contains(where: { $0.id == id }) {
            state.setStyle(id) { $0.material = state.theme.material ?? .glass }
        }
        selection = id
    }
}

private struct IconEditor: View {
    let state: AppState
    let app: AppEntry
    @State private var problem: String?

    /// Wraps onto more rows, so a long list never makes the window's contents wider than the window.
    private static let swatches = [GridItem(.adaptive(minimum: 72), spacing: 6)]

    private var custom: IconStyle { state.config.styles[app.id] ?? IconStyle() }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 20) {
                    IconImage(icons: state.icons, path: app.path, style: state.style(for: app.id))
                        .frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(app.name).font(.title2.bold())
                        Button("Choose Picture…", action: choosePicture)
                        Button("Restore Original") { state.restoreIcons([app.id]) }
                            .disabled(state.config.styles[app.id] == nil)
                        if let problem { Text(problem).foregroundStyle(.red) }
                    }
                }
                Toggle("Always keep the normal macOS icon", isOn: bind(\.keepsOriginal))
            }
            Group {
                Section("Material") {
                    LazyVGrid(columns: Self.swatches) {
                        ForEach([nil] + Material.allCases, id: \.self) { choice in
                            swatch(choice?.name, isChosen: shown.material == choice) {
                                $0.material = choice
                                if choice != nil { $0.art = nil }
                            }
                        }
                    }
                }
                Section("Art style") {
                    LazyVGrid(columns: Self.swatches) {
                        ForEach([nil] + ArtStyle.allCases, id: \.self) { choice in
                            swatch(choice?.name, isChosen: shown.art == choice) {
                                $0.art = choice
                                if choice != nil { $0.material = nil }
                            }
                        }
                    }
                }
                Section("Colour") {
                    Toggle("Tint", isOn: hasTint)
                    if custom.tint != nil {
                        ColorPicker("Tint colour", selection: tint, supportsOpacity: false)
                        slider("Strength", \.tintAmount, 0...1)
                    }
                    slider("Saturation", \.saturation, 0...2)
                    slider("Brightness", \.brightness, -0.4...0.4)
                }
            }
            .disabled(custom.keepsOriginal)
            Section("In the Dock") {
                Toggle("Hide memory", isOn: override(\.hidesMemory))
                Toggle("Hide unread count", isOn: override(\.hidesBadge))
                Toggle("Turn off animation", isOn: override(\.stopsAnimation))
            }
        }
        .formStyle(.grouped)
        .dropDestination(for: URL.self) { (urls: [URL], _: CGPoint) -> Bool in
            urls.first.map(use) ?? false
        }
    }

    private func swatch(_ name: String?, isChosen: Bool, _ edit: @escaping (inout IconStyle) -> Void)
        -> some View
    {
        var style = custom
        edit(&style)
        style.keepsOriginal = false
        return Button {
            state.setStyle(app.id, edit)
        } label: {
            VStack(spacing: 4) {
                IconImage(icons: state.icons, path: app.path, style: style).frame(width: 52, height: 52)
                Text(name ?? "None").font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(isChosen ? Color.accentColor.opacity(0.22) : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .icns]
        if panel.runModal() == .OK, let url = panel.url { _ = use(url) }
    }

    private func use(_ url: URL) -> Bool {
        do {
            try state.setImage(url, for: app.id)
            problem = nil
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }

    private func bind<Value>(_ path: WritableKeyPath<IconStyle, Value>) -> Binding<Value> {
        Binding(
            get: { custom[keyPath: path] },
            set: { new in state.setStyle(app.id) { $0[keyPath: path] = new } })
    }

    /// Before any change, what the theme and the Dock's art style give this icon.
    private var shown: IconStyle { state.style(for: app.id) }

    private var hasTint: Binding<Bool> {
        Binding(
            get: { custom.tint != nil },
            set: { on in state.setStyle(app.id) { $0.tint = on ? RGBA(hex: 0x3F8CFF) : nil } })
    }

    private var tint: Binding<Color> {
        Binding(
            get: { custom.tint?.color ?? .blue },
            set: { new in state.setStyle(app.id) { $0.tint = RGBA(new) } })
    }

    private func slider(
        _ title: String, _ path: WritableKeyPath<IconStyle, Double>, _ range: ClosedRange<Double>
    ) -> some View {
        LabeledContent(title) { Slider(value: bind(path), in: range) }
    }

    private func override(_ path: WritableKeyPath<AppOverride, Bool>) -> Binding<Bool> {
        Binding(
            get: { state.settings.overrides[app.id]?[keyPath: path] ?? false },
            set: { on in
                state.change {
                    var value = $0.settings.overrides[app.id] ?? AppOverride()
                    value[keyPath: path] = on
                    $0.settings.overrides[app.id] = value == AppOverride() ? nil : value
                }
            })
    }
}

// MARK: Memory and motion

private struct LivePane: View {
    let state: AppState
    private let installed = Double(ProcessInfo.processInfo.physicalMemory)

    var body: some View {
        let limit = state.settings.heavyLimit
        Form {
            Section {
                Toggle("Show memory on heavy apps", isOn: state.binding(\.showsMemory))
                Group {
                    LabeledContent("Show it from") {
                        HStack {
                            Slider(value: percent, in: 5...50, step: 1)
                            Text("\(Int((limit * 100).rounded()))%").monospacedDigit().frame(width: 40)
                        }
                    }
                    Toggle("Show heat faces 🥵 🔥", isOn: state.binding(\.sweats))
                    Toggle("Celebrate memory you free", isOn: state.binding(\.showsRelief))
                    Picker("Label", selection: state.binding(\.memoryLabel)) {
                        Text("Amount, such as 3.6 GB").tag(MemoryLabel.amount)
                        Text("Share of memory").tag(MemoryLabel.percent)
                    }
                }
                .disabled(!state.settings.showsMemory)
            } header: {
                Text("Memory")
            } footer: {
                Text(
                    "Apps using at least \(formatBytes(UInt64(limit * installed))) fill up and glow. Right now that is \(state.readings.memory.count) of \(state.running.count) open apps."
                )
                .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Animate icons", isOn: state.binding(\.animates))
                Group {
                    Toggle("Bring popular app icons to life", isOn: state.binding(\.livingIcons))
                    if state.settings.livingIcons {
                        DisclosureGroup("Choose apps") {
                            ForEach(living, id: \.bundleID) { app in
                                Toggle(app.name, isOn: isLiving(app.bundleID))
                            }
                        }
                    }
                    Toggle("Hop when a new message arrives", isOn: state.binding(\.hopsOnUnread))
                    Toggle("Move the weather in its widget", isOn: state.binding(\.livingWeather))
                }
                .disabled(!state.settings.animates)
            } header: {
                Text("Motion")
            } footer: {
                Text(
                    "Turning off Animate icons stops hover, launch and busy effects, and icons that come to life, such as Finder, Chrome and Claude. You can also do this for one app under Icons."
                )
                .foregroundStyle(.secondary)
            }
            Section {
                ForEach(Animal.allCases, id: \.self) { animal in
                    let count = state.settings.herd.count(of: animal)
                    Stepper {
                        HStack {
                            Text("\(animal.emoji)  \(animal.name)")
                            Spacer()
                            Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
                        }
                    } onIncrement: {
                        state.change { $0.settings.herd.add(animal) }
                    } onDecrement: {
                        state.change { $0.settings.herd.remove(animal) }
                    }
                    .disabled(count == 0 && state.settings.herd.isFull)
                }
            } header: {
                Text("Animals")
            } footer: {
                Text(
                    "\(state.settings.herd.animals.count) of \(Herd.limit) on your Dock, in any mix. They nap beside 💤 apps and run from 🔥 ones. More animals use a little more power, and all of them sleep in Low Power Mode."
                )
                .foregroundStyle(.secondary)
            }
            Section {
                Picker("Let unused apps doze 💤", selection: state.binding(\.sleepyHours)) {
                    ForEach(DockSettings.sleepyChoices, id: \.self) { hours in
                        Text(hours == 0 ? "Never" : hours == 1 ? "After 1 hour" : "After \(hours) hours").tag(
                            hours)
                    }
                }
                Toggle("Glow with the music", isOn: state.binding(\.glowsWithMusic))
            } header: {
                Text("Mood")
            } footer: {
                Text(
                    "On battery, the glow and the weather hold still to save power."
                ).foregroundStyle(
                    .secondary)
            }
        }
        .formStyle(.grouped)
    }

    /// Only apps on this Mac.
    private let living = LivingIcon.apps.filter {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil
    }

    private func isLiving(_ bundleID: String) -> Binding<Bool> {
        Binding(
            get: { !state.settings.stillIcons.contains(bundleID) },
            set: { on in
                state.change {
                    if on {
                        $0.settings.stillIcons.remove(bundleID)
                    } else {
                        $0.settings.stillIcons.insert(bundleID)
                    }
                }
            })
    }

    private var percent: Binding<Double> {
        Binding(
            get: { (state.settings.heavyLimit * 100).rounded() },
            set: { new in state.change { $0.settings.heavyLimit = new / 100 } })
    }
}

// MARK: Layouts

private struct LayoutsPane: View {
    let state: AppState
    @State private var tidy: TidyPreview?
    @State private var deleting: Layout?

    var body: some View {
        Form {
            Section {
                ForEach(state.config.layouts) { layout in row(layout) }
                Button("Add Layout", systemImage: "plus") {
                    state.change { $0.addLayout(named: "New Layout") }
                }
            } footer: {
                Text("Switching changes only the Dock. Your apps and windows stay as they are.")
                    .foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Group the pinned apps in “\(state.config.activeLayout.name)” by kind") {
                    if state.config.canUndoTidy {
                        Button("Undo Tidy") { state.change { $0.undoTidy() } }
                    }
                    Button("Tidy…") {
                        tidy = TidyPreview(
                            items: state.config.activeLayout.items, splitsBoxes: state.settings.splitsBoxes)
                    }
                }
                LabeledContent {
                    Button("Remove All") { state.change { $0.activeLayout.removeSpacers() } }
                        .disabled(state.config.activeLayout.spacerCount == 0)
                    Button("Add Spacer") {
                        state.change {
                            $0.activeLayout.pin(PinnedItem(.spacer), at: $0.activeLayout.items.count)
                        }
                    }
                } label: {
                    Text("Spacers in your Dock: \(state.config.activeLayout.spacerCount)")
                }
            } header: {
                Text("Arrange")
            } footer: {
                Text(
                    "Spacers show as dashed boxes only while this page is open. Drag one to move it, drag it off the Dock to remove it, or click it for more. The rest of the time they are plain gaps."
                )
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { state.isArranging = true }
        .onDisappear { state.isArranging = false }
        .sheet(item: $tidy) { preview in TidySheet(state: state, preview: preview) }
        .confirmationDialog(
            "Delete “\(deleting?.name ?? "")”?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { layout in
            Button("Delete Layout", role: .destructive) { state.change { $0.deleteLayout(layout.id) } }
        } message: { _ in
            Text("Its pinned apps and order are removed. The apps themselves are not touched.")
        }
    }

    private func row(_ layout: Layout) -> some View {
        HStack(spacing: 10) {
            let isActive = state.config.activeLayoutID == layout.id
            Button {
                state.change { $0.activate(layout.id) }
            } label: {
                Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isActive ? layout.color.color : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isActive ? "\(layout.name) is active" : "Switch to \(layout.name)")
            ColorPicker(
                "Colour",
                selection: Binding(
                    get: { layout.color.color }, set: { new in edit(layout) { $0.color = RGBA(new) } }),
                supportsOpacity: false
            )
            .labelsHidden()
            TextField(
                "Name",
                text: Binding(get: { layout.name }, set: { new in edit(layout) { $0.name = new } })
            )
            .labelsHidden()
            if let digit = layout.shortcutDigit, state.takenShortcuts.contains(digit) {
                Image(systemName: "exclamationmark.triangle").help("Another app already uses this shortcut.")
            }
            Picker("Shortcut", selection: shortcut(layout)) {
                Text("No shortcut").tag(Int?.none)
                ForEach(1..<10) { Text("⌃⌥\($0)").tag(Int?.some($0)) }
            }
            .labelsHidden()
            .fixedSize()
            Menu {
                Button("Duplicate") {
                    state.change { $0.addLayout(named: layout.name + " Copy", copying: layout) }
                }
                Button("Delete…", role: .destructive) { deleting = layout }
                    .disabled(state.config.layouts.count == 1)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More for \(layout.name)")
        }
    }

    private func edit(_ layout: Layout, _ change: (inout Layout) -> Void) {
        var new = layout
        change(&new)
        state.change { $0.update(new) }
    }

    private func shortcut(_ layout: Layout) -> Binding<Int?> {
        Binding(
            get: { layout.shortcutDigit },
            set: { digit in
                state.change { config in
                    // Two layouts cannot share a shortcut; the newest choice wins.
                    for var other in config.layouts where digit != nil && other.shortcutDigit == digit {
                        other.shortcutDigit = nil
                        config.update(other)
                    }
                    var new = layout
                    new.shortcutDigit = digit
                    config.update(new)
                }
            })
    }
}

struct TidyPreview: Identifiable {
    let id = UUID()
    let items: [PinnedItem]
    let sections: [(name: String, paths: [String])]

    init(items old: [PinnedItem], splitsBoxes: Bool) {
        let group = { (id: String, path: String) in
            // Finder calls itself a productivity app, but people expect it first.
            if id == "com.apple.finder" { return AppGroup.everyday }
            let info = Bundle(path: path)?.infoDictionary
            return AppGroup(category: info?["LSApplicationCategoryType"] as? String)
        }
        items = tidied(old, splitsBoxes: splitsBoxes, group: group)
        sections = items.split { $0.kind == .spacer }.map { section in
            var name = "Folders"
            let paths = section.compactMap { item -> String? in
                switch item.kind {
                case .app(let id, let path):
                    name = group(id, path).name
                    return path
                case .folder(let path): return path
                case .widget, .spacer: return nil
                }
            }
            return (name, paths)
        }.filter { !$0.paths.isEmpty }
    }
}

private struct TidySheet: View {
    let state: AppState
    let preview: TidyPreview
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tidy “\(state.config.activeLayout.name)”").font(.title2.bold())
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(preview.sections, id: \.name) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.name).font(.headline)
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 44), alignment: .leading)],
                                alignment: .leading
                            ) {
                                ForEach(section.paths, id: \.self) { path in
                                    IconImage(icons: state.icons, path: path, style: IconStyle())
                                        .frame(width: 40, height: 40)
                                        .help(appName(path))
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Tidy") {
                    state.change { $0.applyTidy(preview.items) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460, height: 460)
    }
}
