import SwiftUI

@MainActor
struct SettingsView: View {
    @AppStorage(FramePreferenceKeys.showMenuBarIcon) private var showMenuBarIcon = true
    let onMenuBarVisibilityChanged: (Bool) -> Void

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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
