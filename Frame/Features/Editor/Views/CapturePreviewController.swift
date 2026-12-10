import AppKit
import SwiftUI

// FRAME-02 feasibility panel. Independent editor sessions arrive in FRAME-04.
@MainActor
private final class CapturePreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class CapturePreviewController: NSObject, NSWindowDelegate {
    private var panel: CapturePreviewPanel?

    func present(_ image: CGImage, on screen: NSScreen) {
        let window: CapturePreviewPanel
        if let panel {
            window = panel
        } else {
            let newPanel = CapturePreviewPanel(
                contentRect: .zero,
                styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.title = "Frame — Capture Preview"
            newPanel.isReleasedWhenClosed = false
            newPanel.delegate = self
            newPanel.level = .floating
            newPanel.hidesOnDeactivate = false
            newPanel.becomesKeyOnlyIfNeeded = false
            newPanel.collectionBehavior = [.moveToActiveSpace, .canJoinAllApplications]
            panel = newPanel
            window = newPanel
        }

        window.contentViewController = NSHostingController(
            rootView: CapturePreviewView(image: image)
        )
        let available = screen.visibleFrame
        let preferredContentSize = NSSize(width: 800, height: 520)
        let preferredFrame = window.frameRect(forContentRect: NSRect(origin: .zero, size: preferredContentSize))
        let size = NSSize(width: min(preferredFrame.width, available.width),
                          height: min(preferredFrame.height, available.height))
        window.setFrame(NSRect(
            x: available.midX - size.width / 2,
            y: available.midY - size.height / 2,
            width: size.width, height: size.height
        ), display: true)
        // Do not activate the whole application (Settings may be on another Space).
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let closing = notification.object as? NSWindow, closing === panel {
            panel = nil
        }
    }
}

private struct CapturePreviewView: View {
    let image: CGImage

    var body: some View {
        VStack(spacing: 8) {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("\(image.width) × \(image.height) px")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Image dimensions")
        }
        .padding(12)
        .frame(minWidth: 240, minHeight: 160)
    }
}
