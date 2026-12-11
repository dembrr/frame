import Foundation
import CoreGraphics

enum RegionGeometry {
    // Input points use a top-left origin, as do CGImage crop coordinates.
    static func selection(from start: CGPoint, to end: CGPoint, in bounds: CGRect) -> CGRect {
        let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                          width: abs(end.x - start.x), height: abs(end.y - start.y))
        return rect.intersection(bounds)
    }

    static func pixels(for rect: CGRect, scale: CGFloat, bounds: CGRect) -> CGRect? {
        guard scale.isFinite, scale > 0, !rect.isNull, !rect.isEmpty else { return nil }
        let clipped = rect.intersection(bounds)
        guard !clipped.isNull, !clipped.isEmpty else { return nil }
        let x = floor((clipped.minX - bounds.minX) * scale)
        let y = floor((clipped.minY - bounds.minY) * scale)
        let right = min((bounds.width * scale).rounded(), ceil((clipped.maxX - bounds.minX) * scale))
        let bottom = min((bounds.height * scale).rounded(), ceil((clipped.maxY - bounds.minY) * scale))
        guard right > x, bottom > y else { return nil }
        return CGRect(x: x, y: y, width: right - x, height: bottom - y)
    }
}
