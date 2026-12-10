import AppKit
import CoreGraphics

@MainActor
struct PermissionManager {
    func ensureScreenCaptureAccess() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        return CGRequestScreenCaptureAccess()
    }

    func explainScreenCapturePermission() {
        let alert = NSAlert()
        alert.messageText = "Screen recording permission required"
        alert.informativeText = "Allow Frame in System Settings → Privacy & Security → Screen & System Audio Recording. If prompted, quit and reopen Frame, then try Capture Screen again."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApplication.shared.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                if !NSWorkspace.shared.open(url),
                   let settings = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
                    NSWorkspace.shared.open(settings)
                }
            }
        }
    }
}
