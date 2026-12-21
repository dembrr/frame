import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func present(hotkeys: HotkeyManager,
                 onMenuBarVisibilityChanged: @escaping (Bool) -> Void,
                 onAppearanceChanged: @escaping (AppAppearance) -> Void) {
        let target: NSWindow
        if let window {
            target = window
        } else {
            let hosting = NSHostingController(rootView: SettingsView(
                hotkeys: hotkeys,
                onMenuBarVisibilityChanged: onMenuBarVisibilityChanged,
                onAppearanceChanged: onAppearanceChanged
            ))
            let contentHeight = max(hosting.sizeThatFits(in: CGSize(width: 460, height: 2000)).height, 300)
            let created = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: contentHeight),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            created.title = "Frame Settings"
            created.isReleasedWhenClosed = false
            created.collectionBehavior = [.moveToActiveSpace]
            created.contentViewController = hosting
            created.setContentSize(NSSize(width: 460, height: contentHeight))
            created.center()
            window = created
            target = created
        }
        NSApplication.shared.activate()
        target.makeKeyAndOrderFront(nil)
    }
}
