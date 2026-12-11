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
        VStack(spacing: 12) {
            Image(systemName: "viewfinder")
                .font(.system(size: 36, weight: .light))
                .accessibilityHidden(true)
            Text("Frame")
                .font(.title2.weight(.semibold))
            Text("Version \(version)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Divider()
                .padding(.vertical, 4)
            Toggle("Show Menu Bar Icon", isOn: Binding(
                get: { showMenuBarIcon },
                set: { visible in
                    showMenuBarIcon = visible
                    onMenuBarVisibilityChanged(visible)
                }
            ))
            .toggleStyle(.switch)
            Text("Reopen Frame.app to access Settings when the icon is hidden.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Divider()
            HStack {
                Text("Save Location")
                Spacer()
                SaveFolderPicker()
            }
            Toggle("Show Save Notification", isOn: $showSaveNotification)
                .toggleStyle(.switch)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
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
