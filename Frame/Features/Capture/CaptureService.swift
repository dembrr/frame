import CoreGraphics
import Foundation
import ScreenCaptureKit

enum CaptureFailure: LocalizedError {
    case displayUnavailable
    case invalidDimensions
    case unexpectedDimensions

    var errorDescription: String? {
        switch self {
        case .displayUnavailable: "The selected display is no longer available."
        case .invalidDimensions: "The selected display has invalid image dimensions."
        case .unexpectedDimensions: "The screenshot did not match the requested pixel dimensions."
        }
    }
}

struct CaptureService: Sendable {
    func captureDisplay(_ id: CGDirectDisplayID) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: false
        )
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
        guard pixelWidth.isFinite, pixelHeight.isFinite,
              pixelWidth > 0, pixelHeight > 0,
              pixelWidth < CGFloat(Int.max), pixelHeight < CGFloat(Int.max) else {
            throw CaptureFailure.invalidDimensions
        }

        let configuration = SCStreamConfiguration()
        configuration.width = Int(pixelWidth)
        configuration.height = Int(pixelHeight)
        configuration.showsCursor = false
        configuration.capturesAudio = false

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: configuration
        )
        guard image.width == configuration.width, image.height == configuration.height else {
            throw CaptureFailure.unexpectedDimensions
        }
        return image
    }
}
