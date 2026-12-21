import AppKit

enum FramePreferenceKeys {
    static let showMenuBarIcon = "showMenuBarIcon"
    static let saveDirectory = "saveDirectory"
    static let showSaveNotification = "showSaveNotification"
    static let penWidth = "penWidth"
    static let eraserWidth = "eraserWidth"
    static let penColorHex = "penColorHex"
    static let defaultPenColorHex = "FF0000"
}

@MainActor
final class AppCoordinator {
    private let settings = SettingsWindowController()
    private let capture = CaptureCoordinator()
    private lazy var hotkeys = HotkeyManager { [weak self] mode in self?.capture.capture(mode) }
    private lazy var menuBar = MenuBarController(
        onSettings: { [weak self] in self?.showSettings() },
        onCapture: { [weak self] mode in self?.capture.capture(mode) },
        onRetryShortcuts: { [weak self] in self?.registerShortcuts() },
        onHide: { [weak self] in self?.setMenuBarVisible(false) }
    )

    func start() {
        UserDefaults.standard.register(defaults: [
            FramePreferenceKeys.showMenuBarIcon: true,
            FramePreferenceKeys.saveDirectory: "",
            FramePreferenceKeys.showSaveNotification: true,
            FramePreferenceKeys.penWidth: 4.0,
            FramePreferenceKeys.eraserWidth: 20.0,
            FramePreferenceKeys.penColorHex: FramePreferenceKeys.defaultPenColorHex
        ])
        registerShortcuts()
        menuBar.setVisible(UserDefaults.standard.bool(forKey: FramePreferenceKeys.showMenuBarIcon))
    }

    func stop() { hotkeys.stop() }

    private func registerShortcuts() {
        hotkeys.stop()
        let registered = hotkeys.start()
        menuBar.updateShortcuts(registered)
    }

    private func setMenuBarVisible(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: FramePreferenceKeys.showMenuBarIcon)
        menuBar.setVisible(visible)
    }

    func showSettings() {
        settings.present(onMenuBarVisibilityChanged: { [weak self] visible in
            self?.setMenuBarVisible(visible)
        })
    }
}
