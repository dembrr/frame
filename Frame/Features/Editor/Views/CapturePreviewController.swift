import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// Shared by automatic capture and the editor's Copy command. Never renders the UI.
@MainActor
enum ScreenshotClipboard {
    static func pngData(for image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    static func copy(_ image: CGImage, pngData: Data? = nil) -> Bool {
        guard let data = pngData ?? Self.pngData(for: image) else { return false }
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .png) else { return false }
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

@MainActor
private final class CapturePreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// Owns every open editor window. Each capture creates an independent panel,
// editor state and history; closing one window only releases that session.
@MainActor
final class CapturePreviewController: NSObject, NSWindowDelegate {
    private var panels: [ObjectIdentifier: CapturePreviewPanel] = [:]

    func present(_ image: CGImage, on screen: NSScreen, autoCopySucceeded: Bool = true, hasNativeWindowShadow: Bool = false) {
        let window = CapturePreviewPanel(
            contentRect: .zero,
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.title = "Frame"
        // Keep native title-bar chrome; translucency belongs to the content view only.
        window.titlebarAppearsTransparent = false
        window.styleMask.remove(.fullSizeContentView)
        window.backgroundColor = .windowBackgroundColor
        window.isOpaque = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.level = .floating
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.collectionBehavior = [.moveToActiveSpace, .canJoinAllApplications]

        let root = EditorView(
            image: image,
            autoCopySucceeded: autoCopySucceeded,
            hasNativeWindowShadow: hasNativeWindowShadow,
            onCopy: { [weak window] edited in
                guard ScreenshotClipboard.copy(edited) else { return false }
                window?.close()
                return true
            },
            onSaved: { [weak window] url in
                let destinationScreen = window?.screen ?? screen
                window?.close()
                if UserDefaults.standard.bool(forKey: FramePreferenceKeys.showSaveNotification) {
                    ScreenshotSavedToast.show(url: url, on: destinationScreen)
                }
            },
            onClose: { [weak window] in
                window?.close()
            }
        )
        window.contentViewController = NSHostingController(rootView: root)
        window.minSize = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 380, height: 200)).size

        let available = screen.visibleFrame
        let preferredContentSize = NSSize(width: 800, height: 520)
        let preferredFrame = window.frameRect(forContentRect: NSRect(origin: .zero, size: preferredContentSize))
        let size = NSSize(width: min(preferredFrame.width, available.width),
                          height: min(preferredFrame.height, available.height))
        window.setFrame(NSRect(
            x: available.midX - size.width / 2,
            y: available.midY - size.height / 2,
            width: size.width, height: size.height
        ), display: false)

        panels[ObjectIdentifier(window)] = window
        // Do not activate the whole application (Settings may be on another Space).
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? CapturePreviewPanel else { return }
        panels.removeValue(forKey: ObjectIdentifier(closing))
    }
}

// No Notification Center permission and no focus stealing.
@MainActor
private enum ScreenshotSavedToast {
    private static var panel: NSPanel?

    static func show(url: URL, on screen: NSScreen) {
        panel?.close()
        let toast = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 84),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        toast.isReleasedWhenClosed = false
        toast.isOpaque = false
        toast.backgroundColor = .clear
        toast.hasShadow = true
        toast.level = .floating
        toast.hidesOnDeactivate = false
        toast.ignoresMouseEvents = true
        toast.collectionBehavior = [.moveToActiveSpace, .canJoinAllApplications]
        toast.contentViewController = NSHostingController(rootView:
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Screenshot saved").font(.headline)
                    Text(url.deletingLastPathComponent().path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(width: 320, height: 84)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        )
        let visible = screen.visibleFrame
        toast.setFrameOrigin(NSPoint(x: visible.maxX - 336, y: visible.maxY - 100))
        panel = toast
        toast.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak toast] in
            guard let toast, panel === toast else { return }
            toast.close()
            panel = nil
        }
    }
}
