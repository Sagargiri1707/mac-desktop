import AppKit
import Observation
import ServiceManagement
import SwiftUI

/// The "Open at login" setting. macOS keeps it, so it is read from there and never saved by Tide.
@Observable
final class LoginItem {
    private(set) var isOn = false
    private(set) var needsApproval = false
    private(set) var problem: String?

    init() { refresh() }

    /// The setting can also be changed in System Settings.
    func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
    }

    func turn(on: Bool) {
        problem = nil
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            problem = error.localizedDescription
        }
        refresh()
    }
}

struct LoginToggle: View {
    @State private var item = LoginItem()
    @Environment(\.controlActiveState) private var activity

    var body: some View {
        let isOn = Binding<Bool>(get: { item.isOn }, set: { new in item.turn(on: new) })
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Open Tide at login", isOn: isOn)
            if item.needsApproval {
                Button("Allow Tide in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let problem = item.problem {
                Text(problem).foregroundStyle(.red)
            }
        }
        .onChange(of: activity) { item.refresh() }
    }
}
