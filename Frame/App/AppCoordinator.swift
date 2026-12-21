import AppKit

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
        SettingsSchema.prepare()
        applyAppearance(FrameSettings().appearance)
        hotkeys.onChange = { [weak self] in self?.refreshMenuShortcuts() }
        registerShortcuts()
        menuBar.setVisible(UserDefaults.standard.bool(forKey: FramePreferenceKeys.showMenuBarIcon))
    }

    func stop() { hotkeys.stop() }

    private func registerShortcuts() {
        hotkeys.stop()
        hotkeys.start()
    }

    private func refreshMenuShortcuts() {
        menuBar.updateShortcuts(registered: hotkeys.registered, bindings: hotkeys.bindings)
    }

    private func setMenuBarVisible(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: FramePreferenceKeys.showMenuBarIcon)
        menuBar.setVisible(visible)
    }

    private func applyAppearance(_ appearance: AppAppearance) {
        NSApplication.shared.appearance = appearance.appearance
    }

    func showSettings() {
        settings.present(
            hotkeys: hotkeys,
            onMenuBarVisibilityChanged: { [weak self] visible in
                self?.setMenuBarVisible(visible)
            },
            onAppearanceChanged: { [weak self] appearance in
                self?.applyAppearance(appearance)
            }
        )
    }
}
