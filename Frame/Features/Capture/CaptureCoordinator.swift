import AppKit
import CoreGraphics
import OSLog

@MainActor
final class CaptureCoordinator {
    private let permissions = PermissionManager()
    private let service = CaptureService()
    private let preview = CapturePreviewController()
    private let selection = RegionSelectionController()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Frame", category: "Capture")
    private var isCapturing = false

    func capture(_ mode: CaptureMode) {
        logger.info("Requested capture: \(mode.title, privacy: .public)")
        if selection.isSelecting {
            logger.info("Canceling previous region selection")
            selection.cancel()
            if mode == .area { return }
        }
        guard !isCapturing else {
            logger.info("Capture ignored: another capture is in progress")
            return
        }
        // Resolve the target before any UI activation, permission prompt or await.
        let displayID = mode == .screen ? DisplayLocator.underCursor() : nil
        let window = mode == .window ? ActiveWindowResolver.resolve() : nil
        if mode == .screen, displayID == nil {
            showError(CaptureFailure.displayUnavailable.localizedDescription)
            return
        }
        if mode == .window, window == nil {
            showError(CaptureFailure.activeWindowUnavailable.localizedDescription)
            return
        }
        isCapturing = true

        Task { @MainActor [self] in
            guard permissions.ensureScreenCaptureAccess() else {
                isCapturing = false
                permissions.explainScreenCapturePermission()
                return
            }
            switch mode {
            case .screen:
                guard let displayID else { isCapturing = false; return }
                await complete(on: displayID) { try await self.service.captureDisplay(displayID) }
            case .window:
                guard let window else { isCapturing = false; return }
                await complete(on: window.displayID, hasNativeWindowShadow: true) { try await self.service.captureWindow(window) }
            case .area:
                logger.info("Starting region selection")
                selection.select { [weak self] region in
                    guard let self else { return }
                    guard let region else {
                        self.logger.info("Region selection canceled")
                        self.isCapturing = false
                        return
                    }
                    self.logger.info("Region selected: \(Int(region.pixelRect.width)) x \(Int(region.pixelRect.height))")
                    Task { @MainActor in
                        await self.complete(on: region.displayID) { try await self.service.captureRegion(region) }
                    }
                }
            }
        }
    }

    private func complete(on displayID: CGDirectDisplayID, hasNativeWindowShadow: Bool = false, operation: () async throws -> CGImage) async {
        defer { isCapturing = false }
        do {
            let image = try await operation()
            let settings = FrameSettings()
            var autoCopyFailed = false
            if settings.automaticallyCopiesScreenshot {
                let copied = ScreenshotClipboard.copy(image)
                autoCopyFailed = !copied
                if copied {
                    logger.info("Screenshot copied to clipboard")
                } else {
                    logger.error("Automatic clipboard copy failed")
                }
            } else {
                logger.info("Automatic clipboard copy disabled")
            }
            if settings.opensEditorAfterCapture {
                guard let screen = DisplayLocator.screen(for: displayID) ?? NSScreen.main else { throw CaptureFailure.displayUnavailable }
                preview.present(image, on: screen, autoCopyFailed: autoCopyFailed, hasNativeWindowShadow: hasNativeWindowShadow)
                logger.info("Captured image: \(image.width) x \(image.height) pixels")
            } else {
                logger.info("Captured image \(image.width) x \(image.height) pixels; editor opening disabled")
            }
        } catch {
            let nsError = error as NSError
            logger.error("Capture failed: \(nsError.domain, privacy: .public) / \(nsError.code): \(nsError.localizedDescription, privacy: .public)")
            showError((error as? CaptureFailure)?.localizedDescription
                      ?? "Screen capture failed (\(nsError.domain), \(nsError.code)). \(nsError.localizedDescription)")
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
