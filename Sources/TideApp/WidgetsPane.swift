import SwiftUI
import TideCore
import TideSystem

struct WidgetsPane: View {
    let state: AppState

    var body: some View {
        Form {
            Section {
                ForEach(WidgetKind.allCases, id: \.self) { row($0) }
            } footer: {
                Text(
                    "Widgets go into “\(state.config.activeLayout.name)”. Drag them anywhere among your pinned apps."
                )
                .foregroundStyle(.secondary)
            }
            if isShown(.weather) { CitySection(state: state) }
            if isShown(.timer) {
                Section("Timer") {
                    Picker(
                        "Length",
                        selection: Binding(
                            get: { state.config.widgets.timerMinutes },
                            set: { new in state.change { $0.widgets.timerMinutes = new } })
                    ) {
                        ForEach(WidgetSettings.timerChoices, id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func isShown(_ kind: WidgetKind) -> Bool {
        state.config.activeLayout.items.contains { $0.kind == .widget(kind: kind) }
    }

    @ViewBuilder private func row(_ kind: WidgetKind) -> some View {
        let isOn = Binding<Bool>(get: { isShown(kind) }, set: { on in set(kind, on) })
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isOn) {
                Text(kind.name)
                Text(explanation(kind))
            }
            if isShown(kind) {
                if kind == .meeting && state.widgets.calendarPermission != .allowed {
                    Button("Allow Calendar Access…") { Task { await state.widgets.askForCalendar() } }
                }
                if kind == .reminders && state.widgets.remindersPermission != .allowed {
                    Button("Allow Reminders Access…") { Task { await state.widgets.askForReminders() } }
                }
                if kind == .music && state.widgets.musicPermission != .allowed
                    && state.widgets.musicPermission != .notRunning
                {
                    Button("Allow Music Control…") { Task { await state.widgets.askForMusic() } }
                }
            }
        }
    }

    private func explanation(_ kind: WidgetKind) -> String {
        switch kind {
        case .music:
            "Shows the song in Music or Spotify. macOS asks before Tide can use the buttons or show cover art."
        case .meeting:
            "Shows your next meeting with a Join button, and how many invites wait for an answer. Needs Calendar access; events stay on this Mac."
        case .reminders:
            "Shows what is due next. Click the circle to tick it off. Needs Reminders access; nothing leaves this Mac."
        case .weather: "Shows the weather in a city you choose. Only the city is sent, to open-meteo.com."
        case .stats: "Shows CPU, memory and battery."
        case .timer: "Click to start or pause. Plays a sound at the end."
        }
    }

    private func set(_ kind: WidgetKind, _ on: Bool) {
        state.change { config in
            if on {
                config.activeLayout.pin(PinnedItem(.widget(kind: kind)), at: config.activeLayout.items.count)
            } else {
                config.activeLayout.items.removeAll { $0.kind == .widget(kind: kind) }
            }
        }
        guard on else { return }
        // Ask while the user is looking at the switch they just turned on.
        if kind == .meeting { Task { await state.widgets.askForCalendar() } }
        if kind == .reminders { Task { await state.widgets.askForReminders() } }
        if kind == .music { Task { await state.widgets.askForMusic() } }
    }
}

private struct CitySection: View {
    let state: AppState
    @State private var name = ""
    @State private var results: [City] = []
    @State private var message: String?

    var body: some View {
        Section {
            LabeledContent(
                "City",
                value: state.config.widgets.city.map {
                    [$0.name, $0.region].filter { !$0.isEmpty }.joined(separator: ", ")
                }
                    ?? "Not chosen")
            HStack {
                TextField("City", text: $name, prompt: Text("Search for a city")).labelsHidden().onSubmit(
                    search)
                Button("Search", action: search).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let message { Text(message).foregroundStyle(.secondary) }
            ForEach(results, id: \.self) { city in
                Button {
                    state.change { $0.widgets.city = city }
                    results = []
                    name = ""
                } label: {
                    Text(city.name)
                    Text(city.region).foregroundStyle(.secondary)
                }
                .buttonStyle(.link)
            }
        } header: {
            Text("Weather")
        } footer: {
            Link("Weather data by Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!)
        }
    }

    private func search() {
        let wanted = name.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return }
        message = "Searching…"
        Task {
            let found = await WeatherService.search(wanted)
            results = found ?? []
            message =
                found == nil
                ? "The weather service can't be reached. Check your connection and try again."
                : results.isEmpty ? "No city found with that name." : nil
        }
    }
}
