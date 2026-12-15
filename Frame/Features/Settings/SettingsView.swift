import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct SettingsView: View {
    @AppStorage(FramePreferenceKeys.showMenuBarIcon) private var showMenuBarIcon = true
    let onMenuBarVisibilityChanged: (Bool) -> Void
    @AppStorage(FramePreferenceKeys.showSaveNotification) private var showSaveNotification = true

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    var body: some View {
        Form {
            Section {
                Toggle("Show Menu Bar Icon", isOn: Binding(
                    get: { showMenuBarIcon },
                    set: { visible in
                        showMenuBarIcon = visible
                        onMenuBarVisibilityChanged(visible)
                    }
                ))
            } footer: {
                Text("When the icon is hidden, open Frame from Applications again to show Settings.")
            }
            Section("Screenshots") {
                LabeledContent("Save Location") {
                    SaveFolderPicker()
                }
                Toggle("Show Save Notification", isOn: $showSaveNotification)
            }
            Section("About") {
                LabeledContent("Version", value: version)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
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
