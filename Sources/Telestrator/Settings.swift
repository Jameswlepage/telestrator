import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var model: Model
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("General") {
                Toggle("Keep drawings on screen when I stop", isOn: $model.keepsDrawings)
                Toggle("Show toolbar", isOn: $model.toolbarVisible)
                Toggle(isOn: $model.hidesFromCapture) {
                    Text("Hide toolbar from recordings")
                    Text("Some recording apps may still show it.")
                }
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, on in setLogin(on) }
                if let loginError { Text(loginError).foregroundStyle(.red) }
            }
            Section("Shortcuts") {
                Picker("Draw shortcut", selection: $model.prefersOption) {
                    Text("Right ⇧⌥").tag(true)
                    Text("Right ⌘⇧").tag(false)
                }
                if model.prefersOption && !model.optionReady {
                    LabeledContent {
                        Button("Allow…") { AccessibilityAccess.ask() }
                    } label: {
                        Text("Needs Accessibility access")
                        Text("Lets Telestrator keep ⌥ from other apps while you press ⇧⌥. Until then, use right ⌘⇧.")
                    }
                }
                row("Draw, or stop drawing", "Tap \(model.drawKeys)")
                row("Draw while held", "Hold \(model.drawKeys)")
                row("Show or hide toolbar", "Double-tap right ⌘")
            }
            Section("While drawing") {
                row("Pen, arrow, box, number", "J  K  L  N")
                row("Yellow, red, blue, white", "7  8  9  0")
                row("Add arrowhead to last line", ";")
                row("Smaller, bigger", "[  ]")
                row("Undo", "U")
                row("Clear", "Delete")
                row("Stop drawing", "Return")
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 660)
    }

    private func row(_ title: String, _ keys: String) -> some View {
        LabeledContent(title) { Text(keys).foregroundStyle(.secondary) }
    }

    private func setLogin(_ on: Bool) {
        guard on != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
