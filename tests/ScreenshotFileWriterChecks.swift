import Foundation

@main
struct ScreenshotFileWriterChecks {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let directory = root.appendingPathComponent("Screenshots", isDirectory: true)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 6, minute: 0))!
        let original = Data([1, 2, 3])
        let second = Data([4, 5, 6])
        let firstURL = try ScreenshotFileWriter.writePNG(original, to: directory, date: date, createDefaultDirectory: true)
        precondition(firstURL.lastPathComponent == "Screenshot_11_12_2026_06_00.png")
        let secondURL = try ScreenshotFileWriter.writePNG(second, to: directory, date: date)
        precondition(secondURL.lastPathComponent == "Screenshot_11_12_2026_06_00_2.png")
        let firstBytes = try Data(contentsOf: firstURL)
        let secondBytes = try Data(contentsOf: secondURL)
        precondition(firstBytes == original && secondBytes == second)
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            _ = try! ScreenshotFileWriter.writePNG(second, to: directory, date: date)
        }
        let files = try fm.contentsOfDirectory(atPath: directory.path)
        precondition(files.count == 10 && files.contains("Screenshot_11_12_2026_06_00_10.png"))
        let missing = root.appendingPathComponent("Missing", isDirectory: true)
        do {
            _ = try ScreenshotFileWriter.writePNG(original, to: missing, date: date)
            preconditionFailure("Missing custom directory must fail")
        } catch {
            precondition(!fm.fileExists(atPath: missing.path))
        }
        precondition(ScreenshotFileWriter.directory(for: "") == ScreenshotFileWriter.defaultDirectory)
        print("Screenshot file writer checks passed")
    }
}
