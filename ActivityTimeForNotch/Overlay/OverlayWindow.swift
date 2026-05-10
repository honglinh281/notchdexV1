import AppKit
import Combine
import SwiftUI

@MainActor
final class OverlayWindowController: NSWindowController {
    private let viewModel: ActivityViewModel
    private let hostingView: RoundedOverlayHostingView<OverlayRootView>
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: ActivityViewModel) {
        self.viewModel = viewModel
        let panel = OverlayPanel(contentRect: CGRect(origin: .zero, size: viewModel.overlayDisplayMetrics.canvasSize))
        self.hostingView = RoundedOverlayHostingView(rootView: OverlayRootView(viewModel: viewModel))
        super.init(window: panel)
        hostingView.frame = CGRect(origin: .zero, size: viewModel.overlayDisplayMetrics.canvasSize)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView
        startObservingScreenChanges()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func showOverlay() {
        applyWindowSize()
        window?.orderFrontRegardless()
    }

    private func startObservingScreenChanges() {
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.applyWindowSize()
                }
            }
            .store(in: &cancellables)
    }

    private func applyWindowSize() {
        let target = targetScreen()
        let metrics = metrics(for: target)
        viewModel.updateOverlayDisplayMetrics(metrics)
        window?.level = OverlayWindowLevelPolicy.overlayLevel
        window?.setFrame(resolvedFrame(screen: target, metrics: metrics), display: true)
        if window?.isVisible == true {
            window?.orderFrontRegardless()
        }
        logOverlayPlacementIfNeeded(screen: target, metrics: metrics)
    }

    private func resolvedFrame(screen: NSScreen?, metrics: OverlayDisplayMetrics) -> CGRect {
        OverlayWindowFrameResolver.resolve(
            screenFrame: screen?.frame,
            canvasSize: metrics.canvasSize,
            isNotchScreen: isNotchScreen(screen)
        )
    }

    private func targetScreen() -> NSScreen? {
        OverlayScreenResolver.resolveMainScreen()
    }

    private func metrics(for screen: NSScreen?) -> OverlayDisplayMetrics {
        guard let screen else {
            return .base
        }

        return OverlayDisplayMetricsResolver.resolve(
            screenFrame: screen.frame,
            safeAreaTop: screen.safeAreaInsets.top,
            auxiliaryTopLeftWidth: screen.auxiliaryTopLeftArea?.width,
            auxiliaryTopRightWidth: screen.auxiliaryTopRightArea?.width,
            hasNotch: isNotchScreen(screen)
        )
    }

    private func isNotchScreen(_ screen: NSScreen?) -> Bool {
        guard let screen else {
            return false
        }

        return (screen.auxiliaryTopLeftArea != nil || screen.auxiliaryTopRightArea != nil)
            && screen.safeAreaInsets.top > 0
    }

    private func logOverlayPlacementIfNeeded(screen: NSScreen?, metrics: OverlayDisplayMetrics) {
        #if DEBUG
        guard let window, let screen else {
            return
        }

        let expectedFrame = resolvedFrame(screen: screen, metrics: metrics)
        let topDelta = abs(window.frame.maxY - expectedFrame.maxY)
        let levelIsTooLow = window.level.rawValue <= OverlayWindowLevelPolicy.mainMenuLevel.rawValue
        let compactIsSmallerThanHardware = metrics.hardwareNotchSize.width > metrics.compactSize.width + 0.5
            || metrics.hardwareNotchSize.height > metrics.compactSize.height + 0.5
        guard topDelta > 0.5 || levelIsTooLow || compactIsSmallerThanHardware else {
            return
        }

        NSLog(
            "ActivityTimeForNotch overlay placement mismatch: windowMaxY=%.2f expectedMaxY=%.2f screenMaxY=%.2f topOverscan=%.2f safeTop=%.2f auxLeft=%.2f auxRight=%.2f notch=%.2fx%.2f compact=%.2fx%.2f scale=%.3f windowLevel=%d mainMenuLevel=%d",
            window.frame.maxY,
            expectedFrame.maxY,
            screen.frame.maxY,
            OverlayWindowFrameResolver.topOverscan,
            screen.safeAreaInsets.top,
            screen.auxiliaryTopLeftArea?.width ?? 0,
            screen.auxiliaryTopRightArea?.width ?? 0,
            metrics.hardwareNotchSize.width,
            metrics.hardwareNotchSize.height,
            metrics.compactSize.width,
            metrics.compactSize.height,
            metrics.scale,
            window.level.rawValue,
            OverlayWindowLevelPolicy.mainMenuLevel.rawValue
        )
        #endif
    }
}

@MainActor
private final class RoundedOverlayHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
