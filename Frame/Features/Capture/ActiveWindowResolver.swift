import AppKit
import CoreGraphics

struct ActiveWindowTarget: Sendable {
    let id: CGWindowID
    let pid: pid_t
    let displayID: CGDirectDisplayID
}

@MainActor
enum ActiveWindowResolver {
    static func resolve() -> ActiveWindowTarget? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                        kCGNullWindowID) as? [[String: Any]]
        else { return nil }

        // Quartz returns front-to-back order. Restrict to visible normal-level
        // windows of the frontmost external app. Never fall back to another app.
        for window in windows {
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == app.processIdentifier,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let number = window[kCGWindowNumber as String] as? NSNumber,
                  let dictionary = window[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: dictionary as CFDictionary),
                  bounds.width > 0, bounds.height > 0,
                  ((window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 0) > 0
            else { continue }

            let displays = NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, CGFloat)? in
                guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { return nil }
                let overlap = bounds.intersection(CGDisplayBounds(id))
                guard !overlap.isNull, !overlap.isEmpty else { return nil }
                return (id, overlap.width * overlap.height)
            }
            guard let display = displays.max(by: { $0.1 < $1.1 }) else { return nil }
            return ActiveWindowTarget(id: number.uint32Value, pid: app.processIdentifier, displayID: display.0)
        }
        return nil
    }
}
