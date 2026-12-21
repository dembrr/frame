import CoreGraphics
import Foundation

private func makeImage(width: Int, height: Int) -> CGImage {
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for index in stride(from: 0, to: bytes.count, by: 4) {
        bytes[index] = 255
        bytes[index + 1] = 255
        bytes[index + 2] = 255
        bytes[index + 3] = 255
    }
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                   bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}

private func makeAlphaImage() -> CGImage {
    // 20x20 transparent image with one opaque green pixel at (5, 5).
    var bytes = [UInt8](repeating: 0, count: 20 * 20 * 4)
    let offset = (5 * 20 + 5) * 4
    bytes[offset + 1] = 255
    bytes[offset + 3] = 255
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    return CGImage(width: 20, height: 20, bitsPerComponent: 8, bitsPerPixel: 32,
                   bytesPerRow: 20 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}

private func pixel(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    let one = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1))!
    let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

private func isRed(_ p: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
    p.r > 200 && p.g < 60 && p.b < 60
}

private func isWhite(_ p: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
    p.r > 240 && p.g > 240 && p.b > 240
}

@main
enum EditorDocumentChecks {
    @MainActor
    static func main() {
        let document = EditorDocument(image: makeImage(width: 100, height: 80))

        // Selection clipping and integral pixel output.
        precondition(document.validCropRect(from: CGRect(x: -10, y: -5, width: 30, height: 20))
                     == CGRect(x: 0, y: 0, width: 20, height: 15))
        precondition(document.validCropRect(from: CGRect(x: 10.4, y: 10.6, width: 10.3, height: 5.2))
                     == CGRect(x: 10, y: 10, width: 11, height: 6))
        precondition(document.validCropRect(from: CGRect(x: 95, y: 75, width: 40, height: 40))
                     == CGRect(x: 95, y: 75, width: 5, height: 5))
        precondition(document.validCropRect(from: CGRect(x: 110, y: 90, width: 10, height: 10)) == nil)
        precondition(document.validCropRect(from: .zero) == nil)
        // Any non-empty sub-pixel selection covers the whole touched source pixel.
        precondition(document.validCropRect(from: CGRect(x: 5, y: 5, width: 0.2, height: 0.2))
                     == CGRect(x: 5, y: 5, width: 1, height: 1))

        // Reject an out-of-image crop without changing state.
        precondition(!document.crop(to: CGRect(x: 200, y: 200, width: 10, height: 10)))
        precondition(document.pixelSize == CGSize(width: 100, height: 80))
        precondition(!document.canUndo)

        // Annotations render at original pixel coordinates before crop.
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        document.beginStroke(EditorStroke(points: [CGPoint(x: 12, y: 15)], color: red, width: 4, isEraser: false))
        document.extendStroke(to: CGPoint(x: 90, y: 15))
        document.endStroke()
        precondition(isRed(pixel(document.renderedImage(), x: 20, y: 15)))
        precondition(isRed(pixel(document.renderedImage(), x: 80, y: 15)))
        precondition(isWhite(pixel(document.renderedImage(), x: 20, y: 40)))

        // First crop: exact output size and shifted annotation.
        precondition(document.crop(to: CGRect(x: 10, y: 10, width: 30, height: 20)))
        precondition(document.pixelSize == CGSize(width: 30, height: 20))
        precondition(document.renderedImage().width == 30 && document.renderedImage().height == 20)
        precondition(isRed(pixel(document.renderedImage(), x: 10, y: 5)))
        precondition(isWhite(pixel(document.renderedImage(), x: 25, y: 15)))

        // Repeated crop.
        precondition(document.crop(to: CGRect(x: 5, y: 2, width: 10, height: 8)))
        precondition(document.pixelSize == CGSize(width: 10, height: 8))
        precondition(isRed(pixel(document.renderedImage(), x: 5, y: 3)))
        precondition(isWhite(pixel(document.renderedImage(), x: 8, y: 7)))

        // Undo returns to the previous crop, then to the full image with the stroke intact.
        document.undo()
        precondition(document.pixelSize == CGSize(width: 30, height: 20))
        precondition(isRed(pixel(document.renderedImage(), x: 10, y: 5)))
        precondition(document.canRedo)
        document.undo()
        precondition(document.pixelSize == CGSize(width: 100, height: 80))
        precondition(isRed(pixel(document.renderedImage(), x: 20, y: 15)))
        precondition(isWhite(pixel(document.renderedImage(), x: 20, y: 40)))
        document.undo()
        precondition(isWhite(pixel(document.renderedImage(), x: 20, y: 15)))
        precondition(!document.canUndo)
        precondition(document.canRedo)

        // Redo restores each undone operation in order.
        document.redo()
        precondition(isRed(pixel(document.renderedImage(), x: 20, y: 15)))
        precondition(document.canUndo)
        document.redo()
        precondition(document.pixelSize == CGSize(width: 30, height: 20))
        document.redo()
        precondition(document.pixelSize == CGSize(width: 10, height: 8))
        precondition(!document.canRedo)

        // A new operation clears the redo history.
        document.undo()
        document.beginStroke(EditorStroke(points: [CGPoint(x: 2, y: 2), CGPoint(x: 7, y: 2)],
                                          color: red, width: 2, isEraser: false))
        document.endStroke()
        precondition(!document.canRedo)
        document.undo()
        document.redo()
        precondition(document.canRedo == false)

        // Eraser removes only annotations; base pixels remain unchanged.
        let base = makeImage(width: 60, height: 40)
        let eraserDoc = EditorDocument(image: base)
        eraserDoc.beginStroke(EditorStroke(points: [CGPoint(x: 10, y: 20), CGPoint(x: 50, y: 20)],
                                           color: red, width: 6, isEraser: false))
        eraserDoc.endStroke()
        precondition(isRed(pixel(eraserDoc.renderedImage(), x: 30, y: 20)))
        eraserDoc.beginStroke(EditorStroke(points: [CGPoint(x: 30, y: 20)],
                                           color: CGColor(gray: 0, alpha: 1), width: 8, isEraser: true))
        eraserDoc.endStroke()
        precondition(isWhite(pixel(eraserDoc.renderedImage(), x: 30, y: 20)))
        precondition(isRed(pixel(eraserDoc.renderedImage(), x: 12, y: 20)))
        precondition(isRed(pixel(eraserDoc.renderedImage(), x: 48, y: 20)))

        // Editor sessions keep independent documents, crop state and history.
        let sessionA = EditorDocument(image: makeImage(width: 30, height: 20))
        let sessionB = EditorDocument(image: makeImage(width: 30, height: 20))
        sessionA.beginStroke(EditorStroke(points: [CGPoint(x: 8, y: 8), CGPoint(x: 22, y: 8)],
                                          color: red, width: 4, isEraser: false))
        sessionA.endStroke()
        precondition(sessionA.crop(to: CGRect(x: 5, y: 5, width: 10, height: 10)))
        precondition(sessionA.pixelSize == CGSize(width: 10, height: 10))
        precondition(sessionB.pixelSize == CGSize(width: 30, height: 20))
        precondition(isWhite(pixel(sessionB.renderedImage(), x: 8, y: 8)))
        precondition(!sessionB.canUndo && !sessionB.canRedo)

        // Annotation rendering preserves transparency of the original image.
        let alphaDoc = EditorDocument(image: makeAlphaImage())
        let clear = pixel(alphaDoc.renderedImage(), x: 0, y: 0)
        precondition(clear.a == 0)
        alphaDoc.beginStroke(EditorStroke(points: [CGPoint(x: 15, y: 15), CGPoint(x: 18, y: 15)],
                                          color: red, width: 2, isEraser: false))
        alphaDoc.endStroke()
        let stillClear = pixel(alphaDoc.renderedImage(), x: 0, y: 0)
        precondition(stillClear.a == 0)
        let opaque = pixel(alphaDoc.renderedImage(), x: 5, y: 5)
        precondition(opaque.g == 255 && opaque.a == 255)
        let annotated = pixel(alphaDoc.renderedImage(), x: 15, y: 15)
        precondition(annotated.r > 200 && annotated.a > 200)

        print("Editor document checks passed")
    }
}
