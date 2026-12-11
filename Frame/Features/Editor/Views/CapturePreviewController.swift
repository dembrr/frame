import AppKit
import SwiftUI
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Shared by automatic capture and the editor's Copy command. Never renders the UI.
@MainActor
enum ScreenshotClipboard {
    static func copy(_ image: CGImage) -> Bool {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return false }

        let item = NSPasteboardItem()
        guard item.setData(data as Data, forType: .png) else { return false }
        // TIFF provides compatibility with AppKit consumers; PNG preserves alpha.
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let tiff = bitmap.tiffRepresentation {
            _ = item.setData(tiff, forType: .tiff)
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }
}

// FRAME-02 feasibility panel. Independent editor sessions arrive in FRAME-04.
@MainActor
private final class CapturePreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class CapturePreviewController: NSObject, NSWindowDelegate {
    private var panel: CapturePreviewPanel?

    func present(_ image: CGImage, on screen: NSScreen, autoCopySucceeded: Bool = true, hasNativeWindowShadow: Bool = false) {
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
            // Keep native title-bar chrome; translucency belongs to the content view only.
            newPanel.titlebarAppearsTransparent = false
            newPanel.styleMask.remove(.fullSizeContentView)
            newPanel.backgroundColor = .windowBackgroundColor
            newPanel.isOpaque = true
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
            rootView: CapturePreviewView(image: image, autoCopySucceeded: autoCopySucceeded, hasNativeWindowShadow: hasNativeWindowShadow, onCopy: { [weak window] in
                guard ScreenshotClipboard.copy(image) else { return false }
                window?.close()
                return true
            }).id(UUID())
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

@MainActor
private struct CapturePreviewView: View {
    let image: CGImage
    let autoCopySucceeded: Bool
    let hasNativeWindowShadow: Bool
    let onCopy: () -> Bool
    @State private var copyFailed = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                Button {
                    if !onCopy() { copyFailed = true }
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .keyboardShortcut("c", modifiers: .command)
                .help("Copy screenshot and close (⌘C)")
            }
            if copyFailed || !autoCopySucceeded {
                Text("Could not copy the screenshot. Try Copy again.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFit()
                // Window captures already carry their native shadow in the image.
                // Never stack a second shadow over their alpha channel.
                .shadow(color: .black.opacity(hasNativeWindowShadow ? 0 : 0.40), radius: 12, x: 0, y: 5)
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("\(image.width) × \(image.height) px")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Image dimensions")
        }
        .padding(12)
        .frame(minWidth: 240, minHeight: 160)
        .background {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
                    .allowsHitTesting(false)
            } else {
                ZStack {
                    PreviewBackdrop()
                    // Use the default regular glass appearance; macOS owns the
                    // tint and transparency preference. No app-specific opacity.
                    Color.clear
                        .glassEffect(.regular, in: Rectangle())
                }
                .allowsHitTesting(false)
            }
        }
    }
}

// The translucent window backing samples the actual desktop, not the screenshot.
// System materials respect the appearance and accessibility settings of macOS.
private struct PreviewBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
