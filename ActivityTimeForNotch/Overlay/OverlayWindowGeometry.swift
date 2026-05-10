import AppKit

enum OverlayWindowLevelPolicy {
    static let overlayLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
    static let mainMenuLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)))
}

enum OverlayWindowFrameResolver {
    static let topOverscan: CGFloat = 1

    static func resolve(
        screenFrame: CGRect?,
        canvasSize: CGSize,
        isNotchScreen _: Bool
    ) -> CGRect {
        let resolvedScreenFrame = screenFrame ?? CGRect(origin: .zero, size: canvasSize)
        let targetMaxY = resolvedScreenFrame.maxY + topOverscan

        return CGRect(
            x: resolvedScreenFrame.midX - (canvasSize.width / 2),
            y: targetMaxY - canvasSize.height,
            width: canvasSize.width,
            height: canvasSize.height
        )
    }
}

enum OverlayScreenResolver {
    static func resolveMainScreen(
        screens: [NSScreen] = NSScreen.screens,
        mainScreen: NSScreen? = NSScreen.main,
        mainDisplayID: CGDirectDisplayID = CGMainDisplayID()
    ) -> NSScreen? {
        let fallbackIndex = mainScreen.flatMap { mainScreen in
            screens.firstIndex { $0 === mainScreen }
        }
        if let index = preferredScreenIndex(
            displayIDs: screens.map(displayID(for:)),
            mainDisplayID: mainDisplayID,
            fallbackIndex: fallbackIndex
        ) {
            return screens[index]
        }

        return mainScreen ?? screens.first
    }

    static func preferredScreenIndex(
        displayIDs: [CGDirectDisplayID?],
        mainDisplayID: CGDirectDisplayID,
        fallbackIndex: Int?
    ) -> Int? {
        if let index = displayIDs.firstIndex(where: { $0 == mainDisplayID }) {
            return index
        }

        if let fallbackIndex, displayIDs.indices.contains(fallbackIndex) {
            return fallbackIndex
        }

        return displayIDs.indices.first
    }

    private static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (screen.deviceDescription[key] as? NSNumber)?.uint32Value
    }
}

@MainActor
final class OverlayPanel: NSPanel {
    init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = OverlayWindowLevelPolicy.overlayLevel
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        animationBehavior = .utilityWindow
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
