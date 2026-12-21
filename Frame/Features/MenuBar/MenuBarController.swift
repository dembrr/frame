import AppKit

@MainActor
final class MenuBarController: NSObject {
    private var statusItem: NSStatusItem?
    private var captureItems: [CaptureMode: NSMenuItem] = [:]
    private var conflictItem: NSMenuItem?
    private var registered: Set<CaptureMode> = []
    private var bindings: [CaptureMode: ShortcutBinding] = [:]
    private let onSettings: () -> Void
    private let onCapture: (CaptureMode) -> Void
    private let onRetryShortcuts: () -> Void
    private let onHide: () -> Void

    init(onSettings: @escaping () -> Void, onCapture: @escaping (CaptureMode) -> Void,
         onRetryShortcuts: @escaping () -> Void, onHide: @escaping () -> Void) {
        self.onSettings = onSettings
        self.onCapture = onCapture
        self.onRetryShortcuts = onRetryShortcuts
        self.onHide = onHide
        super.init()
    }

    func install() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Frame")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = "Frame"
        if image == nil { item.button?.title = "Frame" }

        let menu = NSMenu()
        for mode in CaptureMode.allCases {
            let entry = NSMenuItem(title: mode.title, action: #selector(captureSelected(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = Int(mode.rawValue)
            menu.addItem(entry)
            captureItems[mode] = entry
        }
        let conflict = NSMenuItem(title: "Shortcut Conflict…", action: #selector(showShortcutConflict), keyEquivalent: "")
        conflict.target = self
        conflict.isHidden = true
        menu.addItem(conflict)
        conflictItem = conflict

        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let hide = NSMenuItem(title: "Hide Menu Bar Icon", action: #selector(hideMenuBarIcon), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Frame", action: #selector(quitFrame), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
        updateShortcuts(registered: registered, bindings: bindings)
    }

    func setVisible(_ visible: Bool) {
        if visible {
            install()
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
            captureItems.removeAll()
            conflictItem = nil
        }
    }

    func updateShortcuts(registered newRegistered: Set<CaptureMode>, bindings newBindings: [CaptureMode: ShortcutBinding]) {
        registered = newRegistered
        bindings = newBindings
        for (mode, entry) in captureItems {
            let label = binding(for: mode).label
            entry.title = registered.contains(mode) ? "\(mode.title)   \(label)" : mode.title
        }
        conflictItem?.isHidden = registered.count == CaptureMode.allCases.count
    }

    private func binding(for mode: CaptureMode) -> ShortcutBinding {
        bindings[mode] ?? mode.defaultBinding
    }

    @objc private func captureSelected(_ sender: NSMenuItem) {
        if let mode = CaptureMode(rawValue: UInt32(sender.tag)) { onCapture(mode) }
    }

    @objc private func showShortcutConflict() {
        let unavailable = CaptureMode.allCases.filter { !registered.contains($0) }
        let alert = NSAlert()
        alert.messageText = "Global shortcuts unavailable"
        alert.informativeText = unavailable.map { "\($0.title): \(binding(for: $0).label)" }.joined(separator: "\n")
            + "\n\nChange them in Settings → Shortcuts, or check System Settings → Keyboard → Keyboard Shortcuts → Screenshots and other apps using these keys. Frame does not change system shortcuts. Capture modes remain available in this menu."
        alert.addButton(withTitle: "Retry")
        alert.addButton(withTitle: "Close")
        NSApplication.shared.activate()
        if alert.runModal() == .alertFirstButtonReturn { onRetryShortcuts() }
    }

    @objc private func hideMenuBarIcon() { onHide() }
    @objc private func openSettings() { onSettings() }
    @objc private func quitFrame() { NSApplication.shared.terminate(nil) }
}
