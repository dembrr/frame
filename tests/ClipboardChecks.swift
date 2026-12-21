import CoreGraphics
import Foundation
import ImageIO

private func makeImage() -> CGImage {
    // 8x8 transparent image with one opaque red pixel.
    var bytes = [UInt8](repeating: 0, count: 8 * 8 * 4)
    let offset = (2 * 8 + 3) * 4
    bytes[offset] = 255
    bytes[offset + 3] = 255
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    return CGImage(width: 8, height: 8, bitsPerComponent: 8, bitsPerPixel: 32,
                   bytesPerRow: 8 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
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

@main
enum ClipboardChecks {
    @MainActor
    static func main() {
        let image = makeImage()
        guard let data = ScreenshotClipboard.pngData(for: image) else {
            fatalError("PNG encoding failed")
        }
        precondition(!data.isEmpty)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            fatalError("PNG decoding failed")
        }
        precondition(decoded.width == 8 && decoded.height == 8)
        let transparent = pixel(decoded, x: 0, y: 0)
        precondition(transparent.a == 0, "PNG export must preserve transparent pixels")
        let opaque = pixel(decoded, x: 3, y: 2)
        precondition(opaque.r == 255 && opaque.g == 0 && opaque.b == 0 && opaque.a == 255)
        print("Clipboard checks passed")
    }
}
