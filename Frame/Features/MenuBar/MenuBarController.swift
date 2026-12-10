import AppKit

@MainActor
final class MenuBarController: NSObject {
    private var statusItem: NSStatusItem?
    private let onSettings: () -> Void
    private let onCapture: () -> Void

    init(onSettings: @escaping () -> Void, onCapture: @escaping () -> Void) {
        self.onSettings = onSettings
        self.onCapture = onCapture
        super.init()
    }

    func install() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Frame")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = "Frame"
        if image == nil {
            item.button?.title = "Frame"
        }

        let menu = NSMenu()
        let capture = NSMenuItem(title: "Capture Screen", action: #selector(captureScreen), keyEquivalent: "")
        capture.target = self
        menu.addItem(capture)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Frame", action: #selector(quitFrame), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }

    @objc private func captureScreen() {
        onCapture()
    }

    @objc private func openSettings() {
        onSettings()
    }

    @objc private func quitFrame() {
        NSApplication.shared.terminate(nil)
    }
}
