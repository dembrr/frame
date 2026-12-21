import AppKit
import Carbon.HIToolbox
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct SettingsView: View {
    @ObservedObject var hotkeys: HotkeyManager
    let onMenuBarVisibilityChanged: (Bool) -> Void
    let onAppearanceChanged: (AppAppearance) -> Void

    @AppStorage(FramePreferenceKeys.showMenuBarIcon) private var showMenuBarIcon = true
    @AppStorage(FramePreferenceKeys.automaticallyCopyScreenshot) private var automaticallyCopy = true
    @AppStorage(FramePreferenceKeys.openEditorAfterCapture) private var openEditorAfterCapture = true
    @AppStorage(FramePreferenceKeys.showSaveNotification) private var showSaveNotification = true
    @AppStorage(FramePreferenceKeys.appearance) private var appearanceRaw = AppAppearance.system.rawValue

    @State private var launchAtLogin = false
    @State private var launchAtLoginError: String?
    @State private var shortcutError: String?
    @StateObject private var recorder = ShortcutRecorder()

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    private var appearanceSelection: Binding<AppAppearance> {
        Binding(
            get: { AppAppearance(rawValue: appearanceRaw) ?? .system },
            set: { appearance in
                appearanceRaw = appearance.rawValue
                onAppearanceChanged(appearance)
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle("Launch at Login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { enabled in setLaunchAtLogin(enabled) }
                ))
                Toggle("Show Menu Bar Icon", isOn: Binding(
                    get: { showMenuBarIcon },
                    set: { visible in
                        showMenuBarIcon = visible
                        onMenuBarVisibilityChanged(visible)
                    }
                ))
                Toggle("Automatically Copy Screenshot", isOn: $automaticallyCopy)
                Toggle("Open Editor After Capture", isOn: $openEditorAfterCapture)
            } footer: {
                Text("When the icon is hidden, open Frame from Applications again to show Settings.")
            }
            Section("Saving") {
                LabeledContent("Save Location") {
                    SaveFolderPicker()
                }
                LabeledContent("Image Format", value: "PNG")
                Toggle("Show Save Notification", isOn: $showSaveNotification)
            }
            Section {
                ForEach(CaptureMode.allCases, id: \.rawValue) { mode in
                    LabeledContent(mode.title) {
                        HStack(spacing: 6) {
                            Button {
                                recorder.start(mode) { binding in
                                    apply(binding, to: mode)
                                }
                            } label: {
                                Text(shortcutButtonTitle(for: mode))
                                    .font(.body.monospacedDigit())
                                    .frame(minWidth: 106)
                            }
                            .buttonStyle(.bordered)
                            .help(recorder.recording == mode ? "Press Esc to cancel" : "Click, then press the new shortcut")
                            Button {
                                reset(mode)
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                            }
                            .buttonStyle(.bordered)
                            .disabled(isAtDefault(mode))
                            .help("Reset to default shortcut")
                        }
                    }
                }
            } header: {
                Text("Shortcuts")
            } footer: {
                if let shortcutError {
                    Text(shortcutError).foregroundStyle(.red)
                } else {
                    Text("Click a shortcut and press the new key combination. Esc cancels recording.")
                }
            }
            Section("Appearance") {
                Picker("Appearance", selection: appearanceSelection) {
                    ForEach(AppAppearance.allCases, id: \.rawValue) { appearance in
                        Text(appearance.title).tag(appearance)
                    }
                }
                .pickerStyle(.menu)
            }
            Section("About") {
                LabeledContent("Version", value: version)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { launchAtLogin = LaunchAtLogin.isEnabled }
        .onDisappear { recorder.cancel() }
        .alert("Could not change Launch at Login", isPresented: Binding(
            get: { launchAtLoginError != nil },
            set: { if !$0 { launchAtLoginError = nil } }
        )) {
            Button("OK", role: .cancel) { launchAtLoginError = nil }
        } message: {
            Text(launchAtLoginError ?? "")
        }
    }

    private func shortcutButtonTitle(for mode: CaptureMode) -> String {
        guard recorder.recording == mode else { return hotkeys.binding(for: mode).label }
        return recorder.needsModifier ? "Use ⌘, ⌥ or ⌃" : "Press shortcut…"
    }

    private func isAtDefault(_ mode: CaptureMode) -> Bool {
        hotkeys.binding(for: mode) == mode.defaultBinding
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.set(enabled)
            launchAtLogin = LaunchAtLogin.isEnabled
            launchAtLoginError = nil
        } catch {
            launchAtLogin = LaunchAtLogin.isEnabled
            launchAtLoginError = error.localizedDescription
        }
    }

    private func apply(_ binding: ShortcutBinding, to mode: CaptureMode) {
        switch hotkeys.update(mode, to: binding) {
        case .success:
            shortcutError = nil
        case .duplicate(let other):
            shortcutError = "\(binding.label) is already used by \(other.title)."
        case .unavailable:
            shortcutError = "Could not register \(binding.label). It may be used by macOS or another app."
        case .invalid:
            shortcutError = "Include ⌘, ⌥ or ⌃ in a shortcut."
        }
    }

    private func reset(_ mode: CaptureMode) {
        switch hotkeys.reset(mode) {
        case .success:
            shortcutError = nil
        case .duplicate(let other):
            shortcutError = "Default \(mode.defaultBinding.label) is already used by \(other.title)."
        case .unavailable:
            shortcutError = "Could not register \(mode.defaultBinding.label). It may be used by macOS or another app."
        case .invalid:
            shortcutError = "Include ⌘, ⌥ or ⌃ in a shortcut."
        }
    }
}

// Captures the next key-down while a shortcut row is recording. Only one local
// monitor exists at a time, and it consumes events only during recording.
@MainActor
final class ShortcutRecorder: ObservableObject {
    @Published private(set) var recording: CaptureMode?
    @Published private(set) var needsModifier = false
    private var monitor: Any?
    private var onCapture: ((ShortcutBinding) -> Void)?

    func start(_ mode: CaptureMode, onCapture: @escaping (ShortcutBinding) -> Void) {
        if recording == mode {
            cancel()
            return
        }
        removeMonitor()
        self.onCapture = onCapture
        needsModifier = false
        recording = mode
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recording != nil else { return event }
            if event.keyCode == UInt16(kVK_Escape) {
                self.cancel()
                return nil
            }
            let binding = ShortcutBinding(
                keyCode: UInt32(event.keyCode),
                modifiers: ShortcutBinding.modifiers(from: event.modifierFlags)
            )
            guard binding.isValidGlobal else {
                self.needsModifier = true
                return nil
            }
            let callback = self.onCapture
            self.recording = nil
            self.needsModifier = false
            self.onCapture = nil
            self.removeMonitor()
            callback?(binding)
            return nil
        }
    }

    func cancel() {
        recording = nil
        needsModifier = false
        onCapture = nil
        removeMonitor()
    }

    private func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

// The same control and persisted preference are shared by Settings and the editor.
@MainActor
struct SaveFolderPicker: View {
    @AppStorage(FramePreferenceKeys.saveDirectory) private var savedPath = ""
    @State private var choosingFolder = false
    @State private var errorMessage: String?

    private var directory: URL { ScreenshotFileWriter.directory(for: savedPath) }

    var body: some View {
        Button {
            choosingFolder = true
        } label: {
            Label(directory.lastPathComponent, systemImage: "folder")
                .lineLimit(1)
        }
        .help("Save Location: " + directory.path)
        .accessibilityLabel("Choose Save Location")
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url):
                savedPath = url.path
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .alert("Could not choose folder", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }
}
