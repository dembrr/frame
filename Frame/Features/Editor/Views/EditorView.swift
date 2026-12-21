import AppKit
import CoreGraphics
import SwiftUI

// Persists a pen color as six uppercase hex digits; malformed values fall back
// to the documented red default instead of producing an invisible stroke.
enum PenColorCodec {
    static func normalizedHex(_ hex: String) -> String {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let body = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard body.count == 6, body.allSatisfy({ $0.isHexDigit }) else {
            return FramePreferenceKeys.defaultPenColorHex
        }
        return body
    }

    static func nsColor(hex: String) -> NSColor {
        let value = UInt32(normalizedHex(hex), radix: 16) ?? 0xFF0000
        return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                       green: CGFloat((value >> 8) & 0xFF) / 255,
                       blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    static func hex(from color: Color) -> String {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else {
            return FramePreferenceKeys.defaultPenColorHex
        }
        let components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map { component -> Int in
            Int((min(max(component, 0), 1) * 255).rounded())
        }
        return String(format: "%02X%02X%02X", components[0], components[1], components[2])
    }
}

enum EditorTool: Equatable {
    case none, pen, eraser, crop
}

private enum CropHandle: CaseIterable, Hashable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
}

private enum CropDrag {
    case creating
    case moving(initial: CGRect, start: CGPoint)
    case resizing(handle: CropHandle, initial: CGRect, start: CGPoint)
}

@MainActor
struct EditorView: View {
    let autoCopySucceeded: Bool
    let hasNativeWindowShadow: Bool
    let onCopy: (CGImage) -> Bool
    let onSaved: (URL) -> Void
    let onClose: () -> Void

    @StateObject private var document: EditorDocument
    @AppStorage(FramePreferenceKeys.saveDirectory) private var savedPath = ""
    @AppStorage(FramePreferenceKeys.penWidth) private var penWidth = 4.0
    @AppStorage(FramePreferenceKeys.eraserWidth) private var eraserWidth = 20.0
    @AppStorage(FramePreferenceKeys.penColorHex) private var penColorHex = FramePreferenceKeys.defaultPenColorHex
    @State private var copyFailed = false
    @State private var saveError: String?
    @State private var writtenFile: URL?
    @State private var tool: EditorTool = .none
    @State private var cropRect: CGRect?
    @State private var cropDrag: CropDrag?
    @State private var isDrawing = false
    @State private var hoverPoint: CGPoint?
    @State private var zoom: CGFloat = 1
    @State private var panOffset: CGSize = .zero
    @State private var panDragStart: CGSize?
    @State private var canvasSize: CGSize = .zero
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    private static let swatches: [Color] = [.black, .white, .red, .yellow, .green, .blue]
    private static let canvasInset: CGFloat = 12
    private static let minZoomRatio: CGFloat = 0.5
    private static let maxZoomRatio: CGFloat = 16

    init(image: CGImage, autoCopySucceeded: Bool, hasNativeWindowShadow: Bool,
         onCopy: @escaping (CGImage) -> Bool, onSaved: @escaping (URL) -> Void,
         onClose: @escaping () -> Void) {
        _document = StateObject(wrappedValue: EditorDocument(image: image))
        self.autoCopySucceeded = autoCopySucceeded
        self.hasNativeWindowShadow = hasNativeWindowShadow
        self.onCopy = onCopy
        self.onSaved = onSaved
        self.onClose = onClose
    }

    private var isCropping: Bool { tool == .crop }
    private var screenScale: CGFloat { max(displayScale, 1) }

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
            statusBar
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
        .background {
            ZoomEventMonitor(onScroll: handleScroll, onMagnify: handleMagnify)
                .frame(width: 0, height: 0)
        }
        .background {
            // Hidden command handlers keep standard macOS shortcuts working
            // without adding visible controls.
            Button("Close") { onClose() }
                .keyboardShortcut("w", modifiers: .command)
                .buttonStyle(.plain)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onExitCommand {
            if isCropping { cancelCrop() } else { onClose() }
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
            Button { document.redo() } label: {
                Label("Redo", systemImage: "arrow.uturn.forward")
            }
            .labelStyle(.iconOnly)
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(!document.canRedo)
            .help("Redo last undone change (⇧⌘Z)")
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
            Text(cropRect == nil ? "Drag on the image to select the area to keep" : "Drag inside to move, or drag a handle to resize")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel") { cancelCrop() }
                .help("Leave Crop without changes (Esc)")
            Button("OK") { applyCrop() }
                .keyboardShortcut(.defaultAction)
                .disabled(cropRect.flatMap { document.validCropRect(from: $0) } == nil)
                .help("Crop to the selection (Enter)")
        }
    }

    private var optionsBar: some View {
        HStack(spacing: 8) {
            if tool == .pen {
                ForEach(Array(Self.swatches.enumerated()), id: \.offset) { _, color in
                    Button { penColorHex = PenColorCodec.hex(from: color) } label: {
                        Circle().fill(color)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Color.gray.opacity(0.7), lineWidth: 1))
                            .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: isSelected(color) ? 2.5 : 0).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pen color")
                }
                ColorPicker("Custom color", selection: penColorBinding, supportsOpacity: false)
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

    private var statusBar: some View {
        HStack(spacing: 10) {
            Text("\(document.display.width) × \(document.display.height) px")
                .accessibilityLabel("Image dimensions")
            if isZoomed {
                Button("Fit") { resetZoom() }
                    .controlSize(.small)
                    .help("Fit image to window")
            }
            Text("\(zoomPercent)%")
                .accessibilityLabel("Zoom level")
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    private var penColorBinding: Binding<Color> {
        Binding(
            get: { Color(nsColor: PenColorCodec.nsColor(hex: penColorHex)) },
            set: { penColorHex = PenColorCodec.hex(from: $0) }
        )
    }

    private func isSelected(_ color: Color) -> Bool {
        PenColorCodec.hex(from: color) == PenColorCodec.normalizedHex(penColorHex)
    }

    private func toolButton(_ target: EditorTool, _ title: String, _ symbol: String) -> some View {
        Button {
            tool = tool == target ? .none : target
            cropRect = nil
            cropDrag = nil
            hoverPoint = nil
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
            let fit = fitScale(for: proxy.size)
            let scale = fit * zoom
            let scaled = CGSize(width: size.width * scale, height: size.height * scale)
            let origin = CGPoint(x: (proxy.size.width - scaled.width) / 2 + panOffset.width,
                                 y: (proxy.size.height - scaled.height) / 2 + panOffset.height)
            ZStack {
                Image(decorative: document.display, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: scaled.width, height: scaled.height)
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
                    .position(x: origin.x + scaled.width / 2, y: origin.y + scaled.height / 2)
                if isCropping, let cropRect {
                    cropOverlay(cropRect, scale: scale, origin: origin, imageSize: size, canvasSize: proxy.size)
                }
                if tool == .eraser, let hoverPoint, scale > 0 {
                    // Visual indication of the eraser footprint in image pixels.
                    let diameter = max(CGFloat(eraserWidth) * scale, 2)
                    Circle()
                        .stroke(Color.white, lineWidth: 1.5)
                        .shadow(color: .black.opacity(0.8), radius: 1)
                        .frame(width: diameter, height: diameter)
                        .position(x: hoverPoint.x, y: hoverPoint.y)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(drag(scale: scale, origin: origin, canvasSize: proxy.size))
            .onTapGesture(count: 2) { toggleFitAndActualSize() }
            .onHover { inside in
                if !inside {
                    hoverPoint = nil
                    NSCursor.arrow.set()
                } else if tool != .none {
                    NSCursor.crosshair.set()
                } else if isZoomed {
                    NSCursor.openHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let location): hoverPoint = location
                case .ended: hoverPoint = nil
                }
            }
            .onAppear { canvasSize = proxy.size }
            .onChange(of: proxy.size) { _, newSize in
                canvasSize = newSize
                panOffset = clampedPan(panOffset, canvas: newSize, scaled: scaledSize(for: newSize))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cropOverlay(_ rect: CGRect, scale: CGFloat, origin: CGPoint, imageSize: CGSize, canvasSize: CGSize) -> some View {
        let r = viewRect(for: rect, scale: scale, origin: origin)
        let imageFrame = CGRect(origin: origin, size: CGSize(width: imageSize.width * scale,
                                                             height: imageSize.height * scale))
        let handles = cropHandlePoints(for: r)
        let output = document.validCropRect(from: rect)
        let labelText = "\(Int(output?.width ?? 0)) × \(Int(output?.height ?? 0)) px"
        let labelWidth: CGFloat = 104
        let labelHeight: CGFloat = 22
        let labelX = min(max(r.minX, 4), max(canvasSize.width - labelWidth - 4, 4))
        let labelY = r.maxY + 6 + labelHeight <= canvasSize.height
            ? r.maxY + 6
            : max(4, r.minY - labelHeight - 6)
        return ZStack {
            Path { path in
                path.addRect(imageFrame)
                path.addRect(r)
            }
            .fill(Color.black.opacity(0.3), style: FillStyle(eoFill: true))
            Rectangle()
                .strokeBorder(Color.white, lineWidth: 1.5)
                .frame(width: max(r.width, 1), height: max(r.height, 1))
                .position(x: r.midX, y: r.midY)
                .shadow(color: .black.opacity(0.6), radius: 1)
            ForEach(handles, id: \.handle) { item in
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 8, height: 8)
                    .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 0.75))
                    .position(x: item.point.x, y: item.point.y)
            }
            Text(labelText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: labelWidth, height: labelHeight)
                .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 4))
                .position(x: labelX + labelWidth / 2, y: labelY + labelHeight / 2)
        }
        .allowsHitTesting(false)
    }

    private func viewRect(for rect: CGRect, scale: CGFloat, origin: CGPoint) -> CGRect {
        CGRect(x: origin.x + rect.minX * scale, y: origin.y + rect.minY * scale,
               width: rect.width * scale, height: rect.height * scale)
    }

    private func cropHandlePoints(for rect: CGRect) -> [(handle: CropHandle, point: CGPoint)] {
        [
            (.topLeft, CGPoint(x: rect.minX, y: rect.minY)),
            (.top, CGPoint(x: rect.midX, y: rect.minY)),
            (.topRight, CGPoint(x: rect.maxX, y: rect.minY)),
            (.right, CGPoint(x: rect.maxX, y: rect.midY)),
            (.bottomRight, CGPoint(x: rect.maxX, y: rect.maxY)),
            (.bottom, CGPoint(x: rect.midX, y: rect.maxY)),
            (.bottomLeft, CGPoint(x: rect.minX, y: rect.maxY)),
            (.left, CGPoint(x: rect.minX, y: rect.midY))
        ]
    }

    private func drag(scale: CGFloat, origin: CGPoint, canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .local)
            .onChanged { value in
                dragChanged(value, scale: scale, origin: origin, canvasSize: canvasSize)
            }
            .onEnded { _ in dragEnded() }
    }

    private func dragChanged(_ value: DragGesture.Value, scale: CGFloat, origin: CGPoint, canvasSize: CGSize) {
        switch tool {
        case .none:
            if panDragStart == nil { panDragStart = panOffset }
            let start = panDragStart ?? .zero
            let proposed = CGSize(width: start.width + value.translation.width,
                                  height: start.height + value.translation.height)
            panOffset = clampedPan(proposed, canvas: canvasSize, scaled: scaledSize(for: canvasSize))
        case .crop:
            updateCropDrag(value, scale: scale, origin: origin)
        case .pen, .eraser:
            let start = imagePoint(value.startLocation, scale: scale, origin: origin)
            let current = imagePoint(value.location, scale: scale, origin: origin)
            if !isDrawing {
                isDrawing = true
                let eraser = tool == .eraser
                document.beginStroke(EditorStroke(
                    points: [start],
                    color: eraser ? CGColor(gray: 0, alpha: 1) : PenColorCodec.nsColor(hex: penColorHex).cgColor,
                    width: CGFloat(eraser ? eraserWidth : penWidth),
                    isEraser: eraser))
            }
            document.extendStroke(to: current)
        }
    }

    private func dragEnded() {
        if isDrawing {
            isDrawing = false
            document.endStroke()
        }
        panDragStart = nil
        cropDrag = nil
    }

    private func updateCropDrag(_ value: DragGesture.Value, scale: CGFloat, origin: CGPoint) {
        let imageSize = document.pixelSize
        let start = imagePoint(value.startLocation, scale: scale, origin: origin)
        let current = imagePoint(value.location, scale: scale, origin: origin)
        if cropDrag == nil {
            if let rect = cropRect {
                let viewR = viewRect(for: rect, scale: scale, origin: origin)
                if let handle = cropHandle(at: value.startLocation, in: viewR) {
                    cropDrag = .resizing(handle: handle, initial: rect, start: start)
                } else if viewR.contains(value.startLocation) {
                    cropDrag = .moving(initial: rect, start: start)
                } else {
                    cropDrag = .creating
                }
            } else {
                cropDrag = .creating
            }
        }
        switch cropDrag {
        case .creating:
            cropRect = CGRect(x: min(start.x, current.x), y: min(start.y, current.y),
                              width: abs(current.x - start.x), height: abs(current.y - start.y))
        case let .moving(initial, dragStart):
            let dx = min(max(current.x - dragStart.x, -initial.minX), imageSize.width - initial.maxX)
            let dy = min(max(current.y - dragStart.y, -initial.minY), imageSize.height - initial.maxY)
            cropRect = initial.offsetBy(dx: dx, dy: dy)
        case let .resizing(handle, initial, dragStart):
            let dx = current.x - dragStart.x
            let dy = current.y - dragStart.y
            var left = initial.minX, right = initial.maxX
            var top = initial.minY, bottom = initial.maxY
            switch handle {
            case .topLeft: left += dx; top += dy
            case .top: top += dy
            case .topRight: right += dx; top += dy
            case .right: right += dx
            case .bottomRight: right += dx; bottom += dy
            case .bottom: bottom += dy
            case .bottomLeft: left += dx; bottom += dy
            case .left: left += dx
            }
            left = min(max(left, 0), imageSize.width)
            right = min(max(right, 0), imageSize.width)
            top = min(max(top, 0), imageSize.height)
            bottom = min(max(bottom, 0), imageSize.height)
            cropRect = CGRect(x: min(left, right), y: min(top, bottom),
                              width: abs(right - left), height: abs(bottom - top))
        case nil:
            break
        }
    }

    private func cropHandle(at point: CGPoint, in viewRect: CGRect) -> CropHandle? {
        let hitRadius: CGFloat = 9
        var best: (handle: CropHandle, distance: CGFloat)?
        for item in cropHandlePoints(for: viewRect) {
            let distance = hypot(point.x - item.point.x, point.y - item.point.y)
            guard distance <= hitRadius else { continue }
            if let current = best {
                if distance < current.distance { best = (item.handle, distance) }
            } else {
                best = (item.handle, distance)
            }
        }
        return best?.handle
    }

    private func imagePoint(_ point: CGPoint, scale: CGFloat, origin: CGPoint) -> CGPoint {
        let size = document.pixelSize
        let safeScale = max(scale, 0.0001)
        let x = (point.x - origin.x) / safeScale
        let y = (point.y - origin.y) / safeScale
        return CGPoint(x: min(max(x, 0), size.width), y: min(max(y, 0), size.height))
    }

    // MARK: Zoom / Pan

    private func fitScale(for canvas: CGSize) -> CGFloat {
        let size = document.pixelSize
        let availableWidth = max(canvas.width - Self.canvasInset * 2, 1)
        let availableHeight = max(canvas.height - Self.canvasInset * 2, 1)
        return min(availableWidth / max(size.width, 1), availableHeight / max(size.height, 1))
    }

    private func scaledSize(for canvas: CGSize) -> CGSize {
        let size = document.pixelSize
        let scale = fitScale(for: canvas) * zoom
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private func clampedPan(_ proposed: CGSize, canvas: CGSize, scaled: CGSize) -> CGSize {
        let limitX = max(0, (scaled.width - canvas.width) / 2)
        let limitY = max(0, (scaled.height - canvas.height) / 2)
        return CGSize(width: min(max(proposed.width, -limitX), limitX),
                      height: min(max(proposed.height, -limitY), limitY))
    }

    private func zoomLimits(for canvas: CGSize) -> ClosedRange<CGFloat> {
        let fit = fitScale(for: canvas)
        let actual = (1 / screenScale) / max(fit, 0.0001)
        let lower = min(1, actual) * Self.minZoomRatio
        let upper = max(1, actual) * Self.maxZoomRatio
        return lower...upper
    }

    private func clampZoom(_ value: CGFloat, canvas: CGSize) -> CGFloat {
        let limits = zoomLimits(for: canvas)
        return min(max(value, limits.lowerBound), limits.upperBound)
    }

    private func handleScroll(_ delta: CGFloat, precise: Bool) {
        guard canvasSize.width > 0, canvasSize.height > 0, delta != 0 else { return }
        let factor = exp(delta * (precise ? 0.01 : 0.08))
        zoom(by: factor)
    }

    private func handleMagnify(_ magnification: CGFloat) {
        zoom(by: 1 + magnification)
    }

    private func zoom(by factor: CGFloat) {
        guard canvasSize.width > 0, canvasSize.height > 0, factor.isFinite, factor > 0 else { return }
        let newZoom = clampZoom(zoom * factor, canvas: canvasSize)
        if abs(newZoom - 1) < 0.001 {
            zoom = 1
            panOffset = .zero
        } else {
            zoom = newZoom
            panOffset = clampedPan(panOffset, canvas: canvasSize, scaled: scaledSize(for: canvasSize))
        }
    }

    private func toggleFitAndActualSize() {
        guard canvasSize.width > 0, canvasSize.height > 0 else { return }
        let fit = fitScale(for: canvasSize)
        let actual = (1 / screenScale) / max(fit, 0.0001)
        if abs(zoom - actual) < 0.005 {
            zoom = 1
        } else {
            zoom = clampZoom(actual, canvas: canvasSize)
        }
        panOffset = .zero
    }

    private func resetZoom() {
        zoom = 1
        panOffset = .zero
    }

    private var isZoomed: Bool {
        abs(zoom - 1) > 0.005 || abs(panOffset.width) > 0.5 || abs(panOffset.height) > 0.5
    }

    private var zoomPercent: Int {
        guard canvasSize.width > 0, canvasSize.height > 0 else { return Int((zoom * 100).rounded()) }
        let scale = fitScale(for: canvasSize) * zoom
        return Int((scale * screenScale * 100).rounded())
    }

    // MARK: Actions

    private func applyCrop() {
        if let cropRect, document.crop(to: cropRect) {
            self.cropRect = nil
            cropDrag = nil
            tool = .none
        }
    }

    private func cancelCrop() {
        cropRect = nil
        cropDrag = nil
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

// Local event monitor only receives scroll-wheel and pinch events for its own
// editor window; it is removed when the editor view leaves the window.
private struct ZoomEventMonitor: NSViewRepresentable {
    var onScroll: (CGFloat, Bool) -> Void
    var onMagnify: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onScroll: onScroll, onMagnify: onMagnify)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.view = view
        context.coordinator.install()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.view = nsView
        context.coordinator.onScroll = onScroll
        context.coordinator.onMagnify = onMagnify
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    @MainActor
    final class Coordinator {
        weak var view: NSView?
        var onScroll: (CGFloat, Bool) -> Void
        var onMagnify: (CGFloat) -> Void
        private var monitor: Any?

        init(onScroll: @escaping (CGFloat, Bool) -> Void, onMagnify: @escaping (CGFloat) -> Void) {
            self.onScroll = onScroll
            self.onMagnify = onMagnify
        }

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { [weak self] event in
                guard let self, let window = self.view?.window, event.window === window else { return event }
                switch event.type {
                case .scrollWheel:
                    let delta = event.scrollingDeltaY
                    if delta != 0 { self.onScroll(delta, event.hasPreciseScrollingDeltas) }
                    return nil
                case .magnify:
                    let magnification = event.magnification
                    if magnification != 0 { self.onMagnify(magnification) }
                    return nil
                default:
                    return event
                }
            }
        }

        func remove() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}
