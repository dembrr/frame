import CoreGraphics
import Foundation

// Pure editing state and rendering for the preview window. Coordinates are image
// pixels with a top-left origin, so output never depends on window size or zoom.
struct EditorStroke: Sendable {
    var points: [CGPoint]
    var color: CGColor
    var width: CGFloat
    var isEraser: Bool
}

struct EditorSnapshot: Sendable {
    var base: CGImage
    var strokes: [EditorStroke]
}

@MainActor
final class EditorDocument: ObservableObject {
    @Published private(set) var base: CGImage
    @Published private(set) var strokes: [EditorStroke] = []
    @Published private(set) var liveStroke: EditorStroke?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    /// Cached composite shown in the window; identical to what Copy and Save output.
    @Published private(set) var display: CGImage
    /// Bumped on every change, so a previously written file is never reused for edited content.
    @Published private(set) var revision = 0
    private var history: [EditorSnapshot] = []
    private var redoStack: [EditorSnapshot] = []

    init(image: CGImage) { base = image; display = image }

    var pixelSize: CGSize { CGSize(width: base.width, height: base.height) }

    /// Image delivered to Copy, Save and the preview. The untouched original is
    /// returned as is, so an unedited capture stays byte-identical.
    func renderedImage() -> CGImage { Self.render(base: base, strokes: strokes) }

    private func refresh() {
        let all = liveStroke.map { strokes + [$0] } ?? strokes
        display = Self.render(base: base, strokes: all)
        revision += 1
    }

    // MARK: Strokes

    func beginStroke(_ stroke: EditorStroke) { liveStroke = stroke; refresh() }

    func extendStroke(to point: CGPoint) {
        liveStroke?.points.append(point)
        refresh()
    }

    func endStroke() {
        guard let stroke = liveStroke else { return }
        liveStroke = nil
        pushHistory()
        strokes.append(stroke)
        refresh()
    }

    // MARK: Crop

    /// Integral pixel rectangle inside the image, or nil when the selection is empty.
    /// Edges are rounded outward so every touched source pixel is kept; callers
    /// display these dimensions as the exact crop output size.
    func validCropRect(from rect: CGRect) -> CGRect? {
        let width = pixelSize.width, height = pixelSize.height
        let clipped = rect.standardized.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !clipped.isNull, clipped.width > 0, clipped.height > 0 else { return nil }
        let left = min(max(floor(clipped.minX), 0), width)
        let top = min(max(floor(clipped.minY), 0), height)
        let right = min(max(ceil(clipped.maxX), 0), width)
        let bottom = min(max(ceil(clipped.maxY), 0), height)
        let integral = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        guard integral.width >= 1, integral.height >= 1 else { return nil }
        return integral
    }

    @discardableResult
    func crop(to rect: CGRect) -> Bool {
        guard let region = validCropRect(from: rect), let cropped = base.cropping(to: region) else { return false }
        pushHistory()
        base = cropped
        strokes = strokes.map { stroke in
            var moved = stroke
            moved.points = stroke.points.map { CGPoint(x: $0.x - region.minX, y: $0.y - region.minY) }
            return moved
        }
        refresh()
        return true
    }

    // MARK: History

    func undo() {
        guard let last = history.popLast() else { return }
        redoStack.append(EditorSnapshot(base: base, strokes: strokes))
        restore(last)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        history.append(EditorSnapshot(base: base, strokes: strokes))
        restore(next)
    }

    private func restore(_ snapshot: EditorSnapshot) {
        base = snapshot.base
        strokes = snapshot.strokes
        liveStroke = nil
        canUndo = !history.isEmpty
        canRedo = !redoStack.isEmpty
        refresh()
    }

    private func pushHistory() {
        history.append(EditorSnapshot(base: base, strokes: strokes))
        redoStack.removeAll()
        canUndo = true
        canRedo = false
    }

    // MARK: Rendering

    static func render(base: CGImage, strokes: [EditorStroke]) -> CGImage {
        guard !strokes.isEmpty else { return base }
        let width = base.width, height = base.height
        let space = base.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        func makeContext() -> CGContext? {
            CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: info)
                ?? CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)
        }
        // Strokes live in their own transparent layer so the eraser can never touch base pixels.
        guard let layerContext = makeContext(), let output = makeContext() else { return base }
        layerContext.translateBy(x: 0, y: CGFloat(height))
        layerContext.scaleBy(x: 1, y: -1)
        layerContext.setLineCap(.round)
        layerContext.setLineJoin(.round)
        for stroke in strokes { draw(stroke, in: layerContext) }
        guard let layer = layerContext.makeImage() else { return base }
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        output.draw(base, in: full)
        output.draw(layer, in: full)
        return output.makeImage() ?? base
    }

    private static func draw(_ stroke: EditorStroke, in context: CGContext) {
        guard let first = stroke.points.first else { return }
        context.saveGState()
        context.setBlendMode(stroke.isEraser ? .clear : .normal)
        context.setStrokeColor(stroke.color)
        context.setLineWidth(stroke.width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.beginPath()
        context.move(to: first)
        if stroke.points.count == 1 {
            context.addLine(to: first) // round cap turns this into a dot
        } else {
            for index in 1..<stroke.points.count {
                let previous = stroke.points[index - 1], current = stroke.points[index]
                let mid = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
                if index == 1 { context.addLine(to: mid) } else { context.addQuadCurve(to: mid, control: previous) }
            }
            context.addLine(to: stroke.points[stroke.points.count - 1])
        }
        context.strokePath()
        context.restoreGState()
    }
}
