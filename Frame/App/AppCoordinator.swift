import AppKit

@MainActor
final class AppCoordinator {
    private let settings = SettingsWindowController()
    private let capture = CaptureCoordinator()
    private lazy var menuBar = MenuBarController(
        onSettings: { [weak self] in self?.showSettings() },
        onCapture: { [weak self] in self?.capture.captureScreen() }
    )

    func start() {
        menuBar.install()
    }

    func showSettings() {
        settings.present()
    }
}
