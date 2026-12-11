import AppKit

@MainActor
final class AppCoordinator {
    private let settings = SettingsWindowController()
    private let capture = CaptureCoordinator()
    private lazy var hotkeys = HotkeyManager { [weak self] mode in self?.capture.capture(mode) }
    private lazy var menuBar = MenuBarController(
        onSettings: { [weak self] in self?.showSettings() },
        onCapture: { [weak self] mode in self?.capture.capture(mode) },
        onRetryShortcuts: { [weak self] in self?.registerShortcuts() }
    )

    func start() {
        menuBar.install()
        registerShortcuts()
    }

    func stop() { hotkeys.stop() }

    private func registerShortcuts() {
        hotkeys.stop()
        let registered = hotkeys.start()
        menuBar.updateShortcuts(registered)
    }

    func showSettings() { settings.present() }
}
