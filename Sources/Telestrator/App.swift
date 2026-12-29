import SwiftUI

@main
struct TelestratorApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Telestrator", systemImage: delegate.model.isDrawing ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle") {
            MenuContent(model: delegate.model)
        }
        Settings { SettingsView(model: delegate.model) }
    }
}

private struct MenuContent: View {
    @Bindable var model: Model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Draw on Screen") { DispatchQueue.main.async { model.start() } } // after the menu closes
        Toggle("Show Toolbar", isOn: $model.toolbarVisible)
        Button("Clear Drawings") { model.clear() }.disabled(!model.hasMarks)
        Divider()
        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        Button("Quit Telestrator") { NSApp.terminate(nil) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    private let chords = ChordWatcher()
    private let shield = OptionShield()
    private var toolbar: ToolbarPanel!

    func applicationDidFinishLaunching(_ n: Notification) {
        NSEvent.isMouseCoalescingEnabled = false
        toolbar = ToolbarPanel(model: model)
        chords.onDrawTap = { [model] in model.toggleDrawing() }
        chords.onDrawHold = { [model] down in down ? model.start(takingKeys: false) : model.stop() }
        chords.onToolbarTap = { [model] in model.toolbarVisible.toggle() }
        chords.canvasHasKeys = { [model] in model.canvas.hasKeys }
        chords.ownsOption = { [shield] in shield.isHiding }
        shield.onChange = { [chords] in DispatchQueue.main.async { chords.poll() } }
        observe()
        chords.start()

        // Notices when Accessibility is allowed or taken away.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateShortcut() }
        }.tolerance = 0.5
        if model.prefersOption, !model.optionReady, !UserDefaults.standard.bool(forKey: "askedForAccess") {
            UserDefaults.standard.set(true, forKey: "askedForAccess")
            AccessibilityAccess.ask()
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.canvas.screensChanged()
                self?.toolbar.keepOnScreen()
            }
        }
        Focus.giveBack()
    }

    // Opening the app again (Spotlight, Finder) brings the toolbar back.
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        model.toolbarVisible = true
        Focus.giveBack()
        return false
    }

    /// Uses ⇧⌥ when it is wanted and allowed, otherwise ⌘⇧.
    private func updateShortcut() {
        let ready = model.prefersOption && AXIsProcessTrusted() && shield.start()
        if !ready { shield.stop() }
        chords.drawKeys = ready ? [.shift, .option] : [.shift, .command]
        if model.optionReady != ready { model.optionReady = ready }
    }

    /// Applies settings now and again whenever they change.
    private func observe() {
        withObservationTracking {
            _ = (model.toolbarVisible, model.hidesFromCapture, model.prefersOption)
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.observe() }
        }
        updateShortcut()
        toolbar.sync()
    }
}

enum Focus {
    /// Launched from Spotlight or Finder we become the front app; step aside so the user's app stays active.
    static func giveBack() {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid(),
              !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }) else { return }
        NSApp.hide(nil) // our panels opt out of hiding
    }
}
