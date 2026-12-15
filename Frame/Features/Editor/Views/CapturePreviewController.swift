import AppKit
import SwiftUI
import CoreGraphics
import ImageIO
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
            rootView: CapturePreviewView(image: image, autoCopySucceeded: autoCopySucceeded, hasNativeWindowShadow: hasNativeWindowShadow, onCopy: { [weak window] edited in
                guard ScreenshotClipboard.copy(edited) else { return false }
                window?.close()
                return true
            }, onSaved: { [weak window] url in
                let destinationScreen = window?.screen ?? screen
                window?.close()
                if UserDefaults.standard.bool(forKey: FramePreferenceKeys.showSaveNotification) {
                    ScreenshotSavedToast.show(url: url, on: destinationScreen)
                }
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

private enum EditorTool { case none, pen, eraser, crop }

@MainActor
private struct CapturePreviewView: View {
    let autoCopySucceeded: Bool
    let hasNativeWindowShadow: Bool
    let onCopy: (CGImage) -> Bool
    let onSaved: (URL) -> Void
    @StateObject private var document: EditorDocument
    @AppStorage(FramePreferenceKeys.saveDirectory) private var savedPath = ""
    @State private var copyFailed = false
    @State private var saveError: String?
    @State private var writtenFile: URL?
    @State private var tool: EditorTool = .none
    @State private var penColor: Color = .red
    @State private var penWidth: Double = 8
    @State private var eraserWidth: Double = 28
    @State private var cropRect: CGRect?
    @State private var isDrawing = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private static let swatches: [Color] = [.black, .white, .red, .yellow, .green, .blue]

    init(image: CGImage, autoCopySucceeded: Bool, hasNativeWindowShadow: Bool,
         onCopy: @escaping (CGImage) -> Bool, onSaved: @escaping (URL) -> Void) {
        _document = StateObject(wrappedValue: EditorDocument(image: image))
        self.autoCopySucceeded = autoCopySucceeded
        self.hasNativeWindowShadow = hasNativeWindowShadow
        self.onCopy = onCopy
        self.onSaved = onSaved
    }

    private var isCropping: Bool { tool == .crop }

    var body: some View {
        VStack(spacing: 8) {
            if isCropping { cropBar } else { mainBar }
            if tool == .pen || tool == .eraser { optionsBar }
            if let saveError {
                Text(saveError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
            if copyFailed || !autoCopySucceeded {
                Text("Could not copy the screenshot. Try Copy again.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            canvas
            Text("\(document.display.width) × \(document.display.height) px")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Image dimensions")
        }
        .padding(12)
        .frame(minWidth: 380, minHeight: 200)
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
                    // Neutral mid-tone so both pale and dark screenshots keep visible edges.
                    Color(white: colorScheme == .dark ? 0.42 : 0.55)
                        .opacity(0.5)
                    // Crop mode shifts the window tone slightly.
                    Color.indigo.opacity(isCropping ? 0.22 : 0)
                }
                .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isCropping)
        .onChange(of: document.revision) { _, _ in writtenFile = nil }
    }

    // MARK: Bars

    private var mainBar: some View {
        HStack(spacing: 8) {
            SaveFolderPicker()
                .frame(maxWidth: 200, alignment: .leading)
            Spacer()
            toolButton(.crop, "Crop", "crop")
            toolButton(.pen, "Pen", "pencil.tip")
            toolButton(.eraser, "Eraser", "eraser")
            Button { document.undo() } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .labelStyle(.iconOnly)
            .keyboardShortcut("z", modifiers: .command)
            .disabled(!document.canUndo)
            .help("Undo last stroke, erase or crop (⌘Z)")
            Divider().frame(height: 18)
            Button {
                if !onCopy(document.renderedImage()) { copyFailed = true }
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .keyboardShortcut("c", modifiers: .command)
            .help("Copy screenshot and close (⌘C)")
            Button {
                save()
            } label: {
                Label("Save", systemImage: "square.and.arrow.down")
            }
            .keyboardShortcut("s", modifiers: .command)
            .help("Save PNG, copy and close (⌘S)")
        }
    }

    private var cropBar: some View {
        HStack(spacing: 8) {
            Text(cropRect == nil ? "Drag on the image to select the area to keep" : "Drag again to change the selection")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel") { cancelCrop() }
                .keyboardShortcut(.cancelAction)
                .help("Leave Crop without changes (Esc)")
            Button("OK") { applyCrop() }
                .keyboardShortcut(.defaultAction)
                .disabled(cropRect.flatMap { document.validCropRect(from: $0) } == nil)
                .help("Crop to the selection")
        }
    }

    private var optionsBar: some View {
        HStack(spacing: 8) {
            if tool == .pen {
                ForEach(Array(Self.swatches.enumerated()), id: \.offset) { _, color in
                    Button { penColor = color } label: {
                        Circle().fill(color)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Color.gray.opacity(0.7), lineWidth: 1))
                            .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: isSelected(color) ? 2.5 : 0).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pen color")
                }
                ColorPicker("Custom color", selection: $penColor, supportsOpacity: false)
                    .labelsHidden()
                    .help("Choose another color")
            }
            Spacer()
            Text(tool == .pen ? "Pen" : "Eraser").font(.caption).foregroundStyle(.secondary)
            Slider(value: tool == .pen ? $penWidth : $eraserWidth, in: tool == .pen ? 2...48 : 4...120)
                .frame(width: 140)
                .help("Thickness for the next stroke")
            Text("\(Int(tool == .pen ? penWidth : eraserWidth)) px")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        .frame(height: 26) // keeps the canvas from jumping when switching Pen and Eraser
    }

    private func isSelected(_ color: Color) -> Bool {
        NSColor(color).usingColorSpace(.sRGB) == NSColor(penColor).usingColorSpace(.sRGB)
    }

    private func toolButton(_ target: EditorTool, _ title: String, _ symbol: String) -> some View {
        Button {
            tool = tool == target ? .none : target
            cropRect = nil
        } label: {
            Label(title, systemImage: symbol)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .tint(tool == target ? .accentColor : nil)
        .help(title)
    }

    // MARK: Canvas

    private var canvas: some View {
        GeometryReader { proxy in
            let size = document.pixelSize
            let available = CGSize(width: max(proxy.size.width - 20, 1), height: max(proxy.size.height - 20, 1))
            let scale = min(available.width / size.width, available.height / size.height)
            let fit = CGSize(width: size.width * scale, height: size.height * scale)
            ZStack {
                Image(decorative: document.display, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: fit.width, height: fit.height)
                    // Window captures already carry their native shadow in the image.
                    // Never stack a second shadow over their alpha channel.
                    .shadow(color: .black.opacity(hasNativeWindowShadow ? 0 : 0.6), radius: 12, x: 0, y: 5)
                    .overlay {
                        if !hasNativeWindowShadow {
                            Rectangle()
                                .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                                .padding(-1)
                                .allowsHitTesting(false)
                        }
                    }
                if isCropping, let cropRect {
                    cropOverlay(cropRect, scale: scale, fit: fit)
                }
            }
            .frame(width: fit.width, height: fit.height)
            .contentShape(Rectangle())
            .gesture(drag(scale: scale), isEnabled: tool != .none)
            .onHover { inside in
                if tool != .none, inside { NSCursor.crosshair.set() } else if !inside { NSCursor.arrow.set() }
            }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cropOverlay(_ rect: CGRect, scale: CGFloat, fit: CGSize) -> some View {
        let r = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
        return ZStack {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: fit))
                path.addRect(r)
            }
            .fill(Color.black.opacity(0.3), style: FillStyle(eoFill: true))
            Rectangle()
                .strokeBorder(Color.white, lineWidth: 1.5)
                .frame(width: r.width, height: r.height)
                .position(x: r.midX, y: r.midY)
                .shadow(color: .black.opacity(0.6), radius: 1)
        }
        .allowsHitTesting(false)
    }

    private func drag(scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in dragChanged(from: value.startLocation, to: value.location, scale: scale) }
            .onEnded { _ in dragEnded() }
    }

    private func dragChanged(from startLocation: CGPoint, to location: CGPoint, scale: CGFloat) {
        let start = imagePoint(startLocation, scale: scale)
        let current = imagePoint(location, scale: scale)
        switch tool {
        case .crop:
            cropRect = CGRect(x: min(start.x, current.x), y: min(start.y, current.y),
                              width: abs(current.x - start.x), height: abs(current.y - start.y))
        case .pen, .eraser:
            if !isDrawing {
                isDrawing = true
                let eraser = tool == .eraser
                document.beginStroke(EditorStroke(
                    points: [start],
                    color: eraser ? CGColor(gray: 0, alpha: 1) : (NSColor(penColor).usingColorSpace(.sRGB)?.cgColor ?? CGColor(red: 1, green: 0, blue: 0, alpha: 1)),
                    width: eraser ? eraserWidth : penWidth,
                    isEraser: eraser))
            }
            document.extendStroke(to: current)
        case .none:
            break
        }
    }

    private func dragEnded() {
        if isDrawing {
            isDrawing = false
            document.endStroke()
        }
    }

    private func imagePoint(_ point: CGPoint, scale: CGFloat) -> CGPoint {
        let size = document.pixelSize
        return CGPoint(x: min(max(point.x / scale, 0), size.width), y: min(max(point.y / scale, 0), size.height))
    }

    // MARK: Actions

    private func applyCrop() {
        if let cropRect, document.crop(to: cropRect) {
            self.cropRect = nil
            tool = .none
        }
    }

    private func cancelCrop() {
        cropRect = nil
        tool = .none
    }

    private func save() {
        saveError = nil
        let image = document.renderedImage()
        let directory = ScreenshotFileWriter.directory(for: savedPath)
        guard let png = ScreenshotClipboard.pngData(for: image) else {
            saveError = "Could not encode the screenshot as PNG."
            return
        }
        do {
            // A retry after a clipboard failure must not duplicate an already saved file.
            let url: URL
            if let writtenFile,
               writtenFile.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL,
               FileManager.default.fileExists(atPath: writtenFile.path) {
                url = writtenFile
            } else {
                url = try ScreenshotFileWriter.writePNG(
                    png, to: directory,
                    createDefaultDirectory: directory.standardizedFileURL == ScreenshotFileWriter.defaultDirectory.standardizedFileURL
                )
                writtenFile = url
            }
            guard ScreenshotClipboard.copy(image, pngData: png) else {
                saveError = "PNG saved as \(url.lastPathComponent), but clipboard copy failed. Try Save again."
                return
            }
            onSaved(url)
        } catch {
            saveError = "Could not save to \(directory.path): \(error.localizedDescription)"
        }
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
