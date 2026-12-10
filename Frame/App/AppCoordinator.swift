import AppKit

@MainActor
final class AppCoordinator {
    private let settings = SettingsWindowController()
    private lazy var menuBar = MenuBarController { [weak self] in
        self?.showSettings()
    }

    func start() {
        menuBar.install()
    }

    func showSettings() {
        settings.present()
    }
}
