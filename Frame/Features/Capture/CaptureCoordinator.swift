import AppKit
import CoreGraphics
import OSLog

@MainActor
final class CaptureCoordinator {
    private let permissions = PermissionManager()
    private let service = CaptureService()
    private let preview = CapturePreviewController()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Frame", category: "Capture")
    private var isCapturing = false

    func captureScreen() {
        guard !isCapturing else { return }
        guard let displayID = DisplayLocator.underCursor() else {
            showError(CaptureFailure.displayUnavailable.localizedDescription)
            return
        }
        isCapturing = true

        // Defer work until the menu action has returned; no timed delay.
        Task { @MainActor in
            defer { isCapturing = false }
            guard permissions.ensureScreenCaptureAccess() else {
                permissions.explainScreenCapturePermission()
                return
            }
            do {
                let image = try await service.captureDisplay(displayID)
                guard let screen = DisplayLocator.screen(for: displayID) else {
                    throw CaptureFailure.displayUnavailable
                }
                preview.present(image, on: screen)
                logger.info("Captured display \(displayID): \(image.width) x \(image.height) pixels")
            } catch {
                let nsError = error as NSError
                logger.error("Capture failed: \(nsError.domain, privacy: .public) / \(nsError.code)")
                showError((error as? CaptureFailure)?.localizedDescription
                          ?? "Screen capture failed. Check screen recording permission and try again.")
            }
        }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Frame could not capture the screen"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        NSApplication.shared.activate()
        alert.runModal()
    }
}
