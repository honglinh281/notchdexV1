import AppKit
import Combine
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayWindowController: OverlayWindowController?
    private var menuBarController: MenuBarController?
    private var viewModel: ActivityViewModel?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let viewModel = ActivityViewModel.makeDefault()
        let overlayWindowController = OverlayWindowController(viewModel: viewModel)
        let menuBarController = MenuBarController(
            overlayWindowController: overlayWindowController,
            viewModel: viewModel
        )

        self.viewModel = viewModel
        self.overlayWindowController = overlayWindowController
        self.menuBarController = menuBarController

        startLifecycleObservers()
        viewModel.start()
        overlayWindowController.showOverlay()
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel?.flush()
    }

    private func startLifecycleObservers() {
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.viewModel?.flush()
                }
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.viewModel?.refreshImmediately()
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .activityTimeResetTodayRequested)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.viewModel?.resetToday()
                }
            }
            .store(in: &cancellables)
    }
}

@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private weak var overlayWindowController: OverlayWindowController?
    private weak var viewModel: ActivityViewModel?

    init(overlayWindowController: OverlayWindowController, viewModel: ActivityViewModel) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.overlayWindowController = overlayWindowController
        self.viewModel = viewModel
        super.init()
        configureMenu()
    }

    private func configureMenu() {
        if let button = statusItem.button {
            let image = (
                NSImage(named: NSImage.Name("StatusBarIcon"))
                ?? NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "Activity Time")
            )?.copy() as? NSImage
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
        }

        let menu = NSMenu()
        menu.addItem(withTitle: "Show Activity Time", action: #selector(showOverlay), keyEquivalent: "o")
        menu.addItem(withTitle: "Reset Today's Usage", action: #selector(resetToday), keyEquivalent: "r")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        statusItem.menu = menu
    }

    @objc private func showOverlay() {
        overlayWindowController?.showOverlay()
    }

    @objc private func resetToday() {
        viewModel?.resetToday()
    }

    @objc private func quit() {
        viewModel?.flush()
        NSApp.terminate(nil)
    }
}

extension Notification.Name {
    static let activityTimeResetTodayRequested = Notification.Name("ActivityTimeResetTodayRequested")
}
