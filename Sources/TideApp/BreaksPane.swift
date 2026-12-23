import SwiftUI
import TideCore

struct BreaksPane: View {
    let state: AppState
    let test: ([BreakReminder]) -> Void

    var body: some View {
        Form {
            Section {
                ForEach(state.config.breaks) { row($0) }
                Button("Add Your Own", systemImage: "plus") {
                    state.change {
                        $0.breaks.append(
                            BreakReminder(name: "Take a walk", emoji: "🚶", minutes: 60, isOn: true))
                    }
                }
            } footer: {
                Text(
                    "A bubble appears above the Dock when a break is due. Five minutes away from the Mac counts as a break, so the time starts again. Nothing appears over full-screen apps."
                )
                .foregroundStyle(.secondary)
            }
            Section {
                Toggle(
                    "Play a soft sound",
                    isOn: Binding(
                        get: { state.config.breakSound },
                        set: { on in state.change { $0.breakSound = on } }))
                Button("Show Me One Now") {
                    let on = state.config.breaks.filter(\.isOn)
                    test(Array((on.isEmpty ? state.config.breaks : on).prefix(1)))
                }
                .disabled(state.config.breaks.isEmpty)
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ item: BreakReminder) -> some View {
        HStack {
            TextField("Emoji", text: bind(item, \.emoji)).labelsHidden().multilineTextAlignment(.leading)
                .frame(width: 40)
            TextField("Name", text: bind(item, \.name)).labelsHidden().multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity)
            Text("every").foregroundStyle(.secondary)
            Picker("Every", selection: bind(item, \.minutes)) {
                ForEach(BreakReminder.minuteChoices, id: \.self) { Text("\($0) min").tag($0) }
            }
            .labelsHidden().fixedSize()
            Toggle("On", isOn: bind(item, \.isOn)).labelsHidden()
                .accessibilityLabel("Remind me: \(item.name)")
            Button("Remove", systemImage: "trash") {
                state.change { $0.breaks.removeAll { $0.id == item.id } }
            }
            .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
    }

    private func bind<Value>(_ item: BreakReminder, _ path: WritableKeyPath<BreakReminder, Value>)
        -> Binding<Value>
    {
        Binding(
            get: { (state.config.breaks.first { $0.id == item.id } ?? item)[keyPath: path] },
            set: { new in
                state.change { config in
                    guard let index = config.breaks.firstIndex(where: { $0.id == item.id }) else { return }
                    config.breaks[index][keyPath: path] = new
                }
            })
    }
}
