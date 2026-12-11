import Foundation
import CoreGraphics

@main
enum RegionGeometryChecks {
    static func main() {
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 80)
        let a = CGPoint(x: 10, y: 20)
        let b = CGPoint(x: 40, y: 50)
        for (start, end) in [(a,b),(b,a),(CGPoint(x: 10,y: 50),CGPoint(x: 40,y: 20)),(CGPoint(x: 40,y: 20),CGPoint(x: 10,y: 50))] {
            let region = RegionGeometry.selection(from: start, to: end, in: bounds)
            precondition(RegionGeometry.pixels(for: region, scale: 2, bounds: bounds) == CGRect(x: 20,y: 40,width: 60,height: 60))
            precondition(RegionGeometry.pixels(for: region, scale: 1, bounds: bounds) == CGRect(x: 10,y: 20,width: 30,height: 30))
        }
        let fractional = CGRect(x: 0.2, y: 1.2, width: 2.1, height: 3.1)
        precondition(RegionGeometry.pixels(for: fractional, scale: 1.5, bounds: bounds) == CGRect(x: 0,y: 1,width: 4,height: 6))
        let clipped = RegionGeometry.selection(from: a, to: CGPoint(x: 200,y: 200), in: bounds)
        precondition(clipped == CGRect(x: 10,y: 20,width: 90,height: 60))
        precondition(RegionGeometry.pixels(for: RegionGeometry.selection(from: a,to: a,in: bounds), scale: 2,bounds: bounds) == nil)
        print("Region geometry checks passed")
    }
}
