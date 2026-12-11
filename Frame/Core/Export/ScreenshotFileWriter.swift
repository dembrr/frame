import Foundation

enum ScreenshotFileWriter {
    static var defaultDirectory: URL {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures", isDirectory: true)
        return pictures.appendingPathComponent("Screenshots", isDirectory: true)
    }

    static func directory(for savedPath: String) -> URL {
        savedPath.isEmpty ? defaultDirectory : URL(fileURLWithPath: savedPath, isDirectory: true)
    }

    static func writePNG(_ data: Data, to directory: URL, date: Date = Date(),
                         createDefaultDirectory: Bool = false) throws -> URL {
        let manager = FileManager.default
        if createDefaultDirectory {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "dd_MM_yyyy_HH_mm"
        let stem = "Screenshot_" + formatter.string(from: date)

        var suffix = 1
        while true {
            let name = stem + (suffix == 1 ? "" : "_\(suffix)") + ".png"
            let url = directory.appendingPathComponent(name, isDirectory: false)
            do {
                // Exclusive creation prevents overwriting even if another editor
                // or process chooses this name between allocation and writing.
                try data.write(to: url, options: .withoutOverwriting)
                return url
            } catch let error as NSError {
                guard (error.domain == NSCocoaErrorDomain && error.code == CocoaError.Code.fileWriteFileExists.rawValue)
                    || (error.domain == NSPOSIXErrorDomain && error.code == Int(EEXIST)) else { throw error }
                suffix += 1
            }
        }
    }
}
