import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func present(onMenuBarVisibilityChanged: @escaping (Bool) -> Void) {
        let target: NSWindow
        if let window {
            target = window
        } else {
            let created = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            created.title = "Frame Settings"
            created.isReleasedWhenClosed = false
            created.collectionBehavior = [.moveToActiveSpace]
            created.contentViewController = NSHostingController(rootView: SettingsView(onMenuBarVisibilityChanged: onMenuBarVisibilityChanged))
            created.center()
            window = created
            target = created
        }
        NSApplication.shared.activate()
        target.makeKeyAndOrderFront(nil)
    }
}
