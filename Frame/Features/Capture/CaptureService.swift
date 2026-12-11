import CoreGraphics
import Foundation
import ScreenCaptureKit

enum CaptureFailure: LocalizedError {
    case displayUnavailable, invalidDimensions, unexpectedDimensions, activeWindowUnavailable, imageUnavailable

    var errorDescription: String? {
        switch self {
        case .displayUnavailable: "The selected display is no longer available."
        case .invalidDimensions: "The selected display has invalid image dimensions."
        case .unexpectedDimensions: "Display dimensions changed or the screenshot did not match the selected pixels. Try again."
        case .activeWindowUnavailable: "No active external window could be identified. Focus a window and try again."
        case .imageUnavailable: "The selected window did not return an image."
        }
    }
}

struct CaptureService: Sendable {
    func captureDisplay(_ id: CGDirectDisplayID) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw CaptureFailure.displayUnavailable
        }

        let pid = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == pid }
        let filter: SCContentFilter
        if ownApps.isEmpty {
            let ownWindows = content.windows.filter { $0.owningApplication?.processID == pid }
            filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        } else {
            filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        }

        let rect = filter.contentRect
        let scale = CGFloat(filter.pointPixelScale)
        let pixelWidth = (rect.width * scale).rounded()
        let pixelHeight = (rect.height * scale).rounded()
        guard pixelWidth.isFinite, pixelHeight.isFinite, pixelWidth > 0, pixelHeight > 0,
              pixelWidth < CGFloat(Int.max), pixelHeight < CGFloat(Int.max) else {
            throw CaptureFailure.invalidDimensions
        }

        let configuration = SCStreamConfiguration()
        configuration.width = Int(pixelWidth)
        configuration.height = Int(pixelHeight)
        configuration.showsCursor = false
        configuration.capturesAudio = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        guard image.width == configuration.width, image.height == configuration.height else {
            throw CaptureFailure.unexpectedDimensions
        }
        return image
    }

    func captureRegion(_ region: SelectedRegion) async throws -> CGImage {
        let image = try await captureDisplay(region.displayID)
        guard CGFloat(image.width) == region.displayPixelSize.width,
              CGFloat(image.height) == region.displayPixelSize.height,
              let cropped = image.cropping(to: region.pixelRect),
              CGFloat(cropped.width) == region.pixelRect.width,
              CGFloat(cropped.height) == region.pixelRect.height else {
            throw CaptureFailure.unexpectedDimensions
        }
        return cropped
    }

    func captureWindow(_ target: ActiveWindowTarget) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: {
            $0.windowID == target.id && $0.owningApplication?.processID == target.pid
        }), target.pid != ProcessInfo.processInfo.processIdentifier else {
            throw CaptureFailure.activeWindowUnavailable
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        // macOS 26 screenshot defaults preserve system framing and native output size.
        let configuration = SCScreenshotConfiguration()
        configuration.showsCursor = false
        configuration.ignoreShadows = false
        configuration.ignoreClipping = true
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CGImage, Error>) in
            SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: configuration) { output, error in
                if let error { continuation.resume(throwing: error) }
                else if let image = output?.sdrImage { continuation.resume(returning: image) }
                else { continuation.resume(throwing: CaptureFailure.imageUnavailable) }
            }
        }
    }
}
