import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func present() {
        let target: NSWindow
        if let window {
            target = window
        } else {
            let created = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 220),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            created.title = "Frame Settings"
            created.isReleasedWhenClosed = false
            created.contentViewController = NSHostingController(rootView: SettingsView())
            created.center()
            window = created
            target = created
        }
        NSApplication.shared.activate()
        target.makeKeyAndOrderFront(nil)
    }
}
