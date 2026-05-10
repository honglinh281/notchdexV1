import AppKit
import CoreGraphics
import Foundation

enum OverlayPresentationState: Equatable {
    case compact
    case expanded

    var surfaceSize: CGSize {
        switch self {
        case .compact:
            return CompactOverlayMetrics.compactSize
        case .expanded:
            return CompactOverlayMetrics.expandedSize
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .compact:
            return CompactOverlayMetrics.compactCornerRadius
        case .expanded:
            return CompactOverlayMetrics.expandedCornerRadius
        }
    }

    func surfaceSize(in metrics: OverlayDisplayMetrics) -> CGSize {
        switch self {
        case .compact:
            return metrics.compactSize
        case .expanded:
            return metrics.expandedSize
        }
    }

    func cornerRadius(in metrics: OverlayDisplayMetrics) -> CGFloat {
        switch self {
        case .compact:
            return metrics.compactCornerRadius
        case .expanded:
            return metrics.expandedCornerRadius
        }
    }
}

enum CompactOverlayMetrics {
    static let canvasSize = CGSize(width: 364, height: 482)
    static let compactSize = CGSize(width: 290, height: 34)
    static let mediaTrackPreviewSize = CGSize(width: 290, height: 71)
    static let expandedSize = CGSize(width: 364, height: 482)
    static let bottomMenuHeight: CGFloat = 48
    static let compactCornerRadius: CGFloat = 8
    static let mediaTrackPreviewCornerRadius: CGFloat = 16
    static let expandedCornerRadius: CGFloat = 24
    static let sideShoulderDepth: CGFloat = 4
    static let sideShoulderHeight: CGFloat = 8
    static let panelMotionDuration: TimeInterval = 0.32
    static let contentFadeDuration: TimeInterval = 0.12
    static let compactCenterMotionDuration: TimeInterval = 1.1
    static let compactHoverExpandDelay: TimeInterval = 0.3
    static let expandedHoverCollapseDelay: TimeInterval = 0.25
    static let mediaTrackPreviewDuration: TimeInterval = 5
}

struct NotchShoulderedSurfaceGeometry: Equatable {
    var bottomRadius: CGFloat
    var sideShoulderDepth: CGFloat
    var sideShoulderHeight: CGFloat

    func resolved(in rect: CGRect) -> NotchShoulderedSurfaceResolvedGeometry {
        let shoulderDepth = min(max(sideShoulderDepth, 0), rect.width / 4)
        let shoulderHeight = min(max(sideShoulderHeight, 0), rect.height / 2)
        let usableBodyWidth = max(0, rect.width - (2 * shoulderDepth))
        let resolvedBottomRadius = min(max(bottomRadius, 0), usableBodyWidth / 2, rect.height / 2)

        return NotchShoulderedSurfaceResolvedGeometry(
            rect: rect,
            bottomRadius: resolvedBottomRadius,
            sideShoulderDepth: shoulderDepth,
            sideShoulderHeight: shoulderHeight
        )
    }
}

struct NotchShoulderedSurfaceResolvedGeometry: Equatable {
    var rect: CGRect
    var bottomRadius: CGFloat
    var sideShoulderDepth: CGFloat
    var sideShoulderHeight: CGFloat

    var leftBodyX: CGFloat { rect.minX + sideShoulderDepth }
    var rightBodyX: CGFloat { rect.maxX - sideShoulderDepth }
    var shoulderEndY: CGFloat { rect.minY + sideShoulderHeight }
    var bottomArcStartY: CGFloat { rect.maxY - bottomRadius }

    var topLeft: CGPoint { CGPoint(x: rect.minX, y: rect.minY) }
    var topRight: CGPoint { CGPoint(x: rect.maxX, y: rect.minY) }
    var rightShoulderEnd: CGPoint { CGPoint(x: rightBodyX, y: shoulderEndY) }
    var leftShoulderEnd: CGPoint { CGPoint(x: leftBodyX, y: shoulderEndY) }
    var rightBottomEdgeStart: CGPoint { CGPoint(x: rightBodyX, y: bottomArcStartY) }
    var rightBottomArcEnd: CGPoint { CGPoint(x: rightBodyX - bottomRadius, y: rect.maxY) }
    var leftBottomArcStart: CGPoint { CGPoint(x: leftBodyX + bottomRadius, y: rect.maxY) }
    var leftBottomEdgeEnd: CGPoint { CGPoint(x: leftBodyX, y: bottomArcStartY) }
}

enum OverlayCompactMode: Equatable {
    case activity
    case media
    case mediaTrackPreview
    case pomodoro

    var surfaceSize: CGSize {
        switch self {
        case .mediaTrackPreview:
            return CompactOverlayMetrics.mediaTrackPreviewSize
        case .activity, .media, .pomodoro:
            return CompactOverlayMetrics.compactSize
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .mediaTrackPreview:
            return CompactOverlayMetrics.mediaTrackPreviewCornerRadius
        case .activity, .media, .pomodoro:
            return CompactOverlayMetrics.compactCornerRadius
        }
    }

    var expandedTab: OverlayTab {
        switch self {
        case .activity:
            return .activity
        case .media, .mediaTrackPreview:
            return .media
        case .pomodoro:
            return .pomodoro
        }
    }

    func surfaceSize(in metrics: OverlayDisplayMetrics) -> CGSize {
        switch self {
        case .mediaTrackPreview:
            return metrics.mediaTrackPreviewCompactSize
        case .activity, .media, .pomodoro:
            return metrics.compactSize
        }
    }

    func cornerRadius(in metrics: OverlayDisplayMetrics) -> CGFloat {
        switch self {
        case .mediaTrackPreview:
            return metrics.mediaTrackPreviewCompactCornerRadius
        case .activity, .media, .pomodoro:
            return metrics.compactCornerRadius
        }
    }
}

enum OverlayExpandedLayoutMetrics {
    static func bottomMenuCenterY(for surfaceSize: CGSize) -> CGFloat {
        surfaceSize.height - (CompactOverlayMetrics.bottomMenuHeight / 2)
    }
}

struct OverlayDisplayMetrics: Equatable {
    var scale: CGFloat
    var canvasSize: CGSize
    var compactSize: CGSize
    var mediaTrackPreviewCompactSize: CGSize
    var expandedSize: CGSize
    var compactCornerRadius: CGFloat
    var mediaTrackPreviewCompactCornerRadius: CGFloat
    var expandedCornerRadius: CGFloat
    var hardwareNotchSize: CGSize

    static let base = OverlayDisplayMetrics(scale: 1)

    init(scale: CGFloat, hardwareNotchSize: CGSize = .zero) {
        self.scale = scale
        let scaledCompactSize = Self.scaled(CompactOverlayMetrics.compactSize, by: scale)
        let compactHeight = hardwareNotchSize.height > 0
            ? max(scaledCompactSize.height, hardwareNotchSize.height + (2 * scale))
            : scaledCompactSize.height

        self.compactSize = CGSize(
            width: max(scaledCompactSize.width, hardwareNotchSize.width),
            height: compactHeight
        )
        let scaledTrackPreviewSize = Self.scaled(CompactOverlayMetrics.mediaTrackPreviewSize, by: scale)
        let trackPreviewHeight = hardwareNotchSize.height > 0
            ? max(scaledTrackPreviewSize.height, hardwareNotchSize.height + (2 * scale))
            : scaledTrackPreviewSize.height
        self.mediaTrackPreviewCompactSize = CGSize(
            width: max(scaledTrackPreviewSize.width, hardwareNotchSize.width),
            height: trackPreviewHeight
        )
        self.expandedSize = Self.scaled(CompactOverlayMetrics.expandedSize, by: scale)
        self.canvasSize = CGSize(
            width: max(Self.scaled(CompactOverlayMetrics.canvasSize, by: scale).width, self.compactSize.width, self.mediaTrackPreviewCompactSize.width, self.expandedSize.width),
            height: max(Self.scaled(CompactOverlayMetrics.canvasSize, by: scale).height, self.compactSize.height, self.mediaTrackPreviewCompactSize.height, self.expandedSize.height)
        )
        self.compactCornerRadius = CompactOverlayMetrics.compactCornerRadius * scale
        self.mediaTrackPreviewCompactCornerRadius = CompactOverlayMetrics.mediaTrackPreviewCornerRadius * scale
        self.expandedCornerRadius = CompactOverlayMetrics.expandedCornerRadius * scale
        self.hardwareNotchSize = hardwareNotchSize
    }

    func scaledSize(_ size: CGSize) -> CGSize {
        Self.scaled(size, by: scale)
    }

    private static func scaled(_ size: CGSize, by scale: CGFloat) -> CGSize {
        CGSize(width: size.width * scale, height: size.height * scale)
    }
}

struct OverlayHardwareNotchMetrics: Equatable {
    static let baselineSize = CGSize(width: 185, height: 32)

    var isNotched: Bool
    var notchSize: CGSize

    static let none = OverlayHardwareNotchMetrics(isNotched: false, notchSize: .zero)

    init(isNotched: Bool, notchSize: CGSize) {
        self.isNotched = isNotched
        self.notchSize = notchSize
    }

    init(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeftWidth: CGFloat?,
        auxiliaryTopRightWidth: CGFloat?,
        hasNotch: Bool
    ) {
        guard hasNotch else {
            self = .none
            return
        }

        let notchWidth: CGFloat
        if let auxiliaryTopLeftWidth,
           let auxiliaryTopRightWidth,
           auxiliaryTopLeftWidth > 0,
           auxiliaryTopRightWidth > 0,
           screenFrame.width > auxiliaryTopLeftWidth + auxiliaryTopRightWidth {
            notchWidth = screenFrame.width - auxiliaryTopLeftWidth - auxiliaryTopRightWidth
        } else {
            notchWidth = 0
        }

        self.isNotched = true
        self.notchSize = CGSize(
            width: max(0, notchWidth),
            height: max(0, safeAreaTop)
        )
    }
}

enum OverlayDisplayMetricsResolver {
    static let baselineScreenSize = CGSize(width: 1512, height: 982)
    static let baselineNotchSafeAreaTop: CGFloat = 32
    static let minimumScale: CGFloat = 0.85
    static let maximumScale: CGFloat = 2.40

    static func resolve(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeftWidth: CGFloat? = nil,
        auxiliaryTopRightWidth: CGFloat? = nil,
        hasNotch: Bool
    ) -> OverlayDisplayMetrics {
        guard hasNotch else {
            return .base
        }

        let hardwareNotch = OverlayHardwareNotchMetrics(
            screenFrame: screenFrame,
            safeAreaTop: safeAreaTop,
            auxiliaryTopLeftWidth: auxiliaryTopLeftWidth,
            auxiliaryTopRightWidth: auxiliaryTopRightWidth,
            hasNotch: hasNotch
        )
        let screenScale = screenFrame.height > 0
            ? screenFrame.height / baselineScreenSize.height
            : 1
        let safeAreaScale = hardwareNotch.notchSize.height > 0
            ? hardwareNotch.notchSize.height / OverlayHardwareNotchMetrics.baselineSize.height
            : nil
        let notchWidthScale = hardwareNotch.notchSize.width > 0
            ? hardwareNotch.notchSize.width / OverlayHardwareNotchMetrics.baselineSize.width
            : nil
        let rawScale = preferredScale(
            safeAreaScale: safeAreaScale,
            notchWidthScale: notchWidthScale,
            screenScale: screenScale
        )

        return OverlayDisplayMetrics(scale: clamped(rawScale), hardwareNotchSize: hardwareNotch.notchSize)
    }

    private static func preferredScale(
        safeAreaScale: CGFloat?,
        notchWidthScale: CGFloat?,
        screenScale: CGFloat
    ) -> CGFloat {
        let measuredScales = [safeAreaScale, notchWidthScale].compactMap { scale in
            scale?.isFinite == true ? scale : nil
        }

        guard !measuredScales.isEmpty else {
            return screenScale
        }

        let measuredScale = measuredScales.max() ?? 1
        let measuredScaleLooksFixed = abs(measuredScale - 1) < 0.03 && abs(screenScale - 1) > 0.03
        if measuredScaleLooksFixed {
            return screenScale
        }

        return measuredScale
    }

    private static func clamped(_ scale: CGFloat) -> CGFloat {
        guard scale.isFinite else {
            return 1
        }

        return min(max(scale, minimumScale), maximumScale)
    }
}

enum ActivityCompactTimeFormatter {
    static func usage(_ duration: TimeInterval) -> String {
        let totalMinutes = max(0, Int(duration / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 {
            return "\(hours)h\(String(format: "%02d", minutes))m"
        }

        return "\(minutes)m"
    }
}

struct CompactNotchMotionOffsets: Equatable {
    var leadingX: CGFloat
    var trailingX: CGFloat
}

enum CompactNotchMotionMetrics {
    static func offsets(
        progress: CGFloat,
        width: CGFloat,
        padding: CGFloat,
        iconWidth: CGFloat,
        textWidth: CGFloat,
        reduceMotion: Bool
    ) -> CompactNotchMotionOffsets {
        guard reduceMotion == false else {
            return CompactNotchMotionOffsets(leadingX: 0, trailingX: 0)
        }

        let clampedProgress = min(max(progress, 0), 1)
        let centerX = width / 2
        let leadingCenterX = padding + (iconWidth / 2)
        let trailingCenterX = width - padding - (max(textWidth, 0) / 2)

        return CompactNotchMotionOffsets(
            leadingX: (centerX - leadingCenterX) * clampedProgress,
            trailingX: (centerX - trailingCenterX) * clampedProgress
        )
    }
}

struct MediaTrackPreviewMarqueeMetrics: Equatable {
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let centeredContentWidth: CGFloat
    let longContentStartOffset: CGFloat
    let loopGap: CGFloat
    let scrollSpeed: CGFloat
    let minimumDuration: Double

    init(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        centeredContentWidth: CGFloat? = nil,
        longContentStartOffset: CGFloat = 53,
        loopGap: CGFloat = 24,
        scrollSpeed: CGFloat = 32,
        minimumDuration: Double = 1.2
    ) {
        let resolvedCenteredContentWidth = centeredContentWidth ?? max(0, viewportWidth - 80)

        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.centeredContentWidth = min(viewportWidth, max(0, resolvedCenteredContentWidth))
        self.longContentStartOffset = max(0, longContentStartOffset)
        self.loopGap = loopGap
        self.scrollSpeed = scrollSpeed
        self.minimumDuration = minimumDuration
    }

    var needsScrolling: Bool {
        contentWidth > centeredContentWidth + 1
    }

    var travelDistance: CGFloat {
        contentWidth + loopGap
    }

    var startOffset: CGFloat {
        needsScrolling ? longContentStartOffset : 0
    }

    var endOffset: CGFloat {
        needsScrolling ? longContentStartOffset - travelDistance : 0
    }

    var duration: Double {
        max(minimumDuration, Double(travelDistance / scrollSpeed))
    }
}

enum MediaTrackPreviewContentWidth {
    private static let noteWidth: CGFloat = 16
    private static let iconToTextSpacing: CGFloat = 4
    private static let labelToLineSpacing: CGFloat = 2
    private static let label = "Now playing:"

    static func estimatedWidth(for line: String) -> CGFloat {
        noteWidth
            + iconToTextSpacing
            + measuredWidth(label, font: .systemFont(ofSize: 15, weight: .regular))
            + labelToLineSpacing
            + measuredWidth(line, font: .systemFont(ofSize: 15, weight: .regular))
    }

    private static func measuredWidth(_ string: String, font: NSFont) -> CGFloat {
        ceil((string as NSString).size(withAttributes: [.font: font]).width)
    }
}

struct UsageEntry: Codable, Equatable {
    var identifier: String
    var displayName: String
    var duration: TimeInterval
}

struct UsageSnapshot: Equatable {
    var dateKey: String
    var capturedAt: Date
    var totalUsage: TimeInterval
    var elapsedToday: TimeInterval
    var longestStretch: TimeInterval
    var activeApplication: ActiveApplicationSample?
    var activeApplicationDuration: TimeInterval?
    var appItems: [ActivityUsageItem]
    var websiteItems: [WebsiteUsageItem]

    static func empty(date: Date = Date(), calendar: Calendar = .current) -> UsageSnapshot {
        UsageSnapshot(
            dateKey: DateKeyFormatter.string(from: date, calendar: calendar),
            capturedAt: date,
            totalUsage: 0,
            elapsedToday: max(date.timeIntervalSince(calendar.startOfDay(for: date)), 1),
            longestStretch: 0,
            activeApplication: nil,
            activeApplicationDuration: nil,
            appItems: [],
            websiteItems: []
        )
    }

    static func history(
        for date: Date,
        currentDate: Date,
        calendar: Calendar = .current,
        record: UsageDayRecord?
    ) -> UsageSnapshot {
        let selectedDate = calendar.startOfDay(for: date)
        let isToday = calendar.isDate(selectedDate, inSameDayAs: currentDate)
        let capturedAt = isToday ? currentDate : selectedDate
        let elapsed = isToday
            ? ActivityMetrics.elapsedToday(at: currentDate, calendar: calendar)
            : ActivityMetrics.fullDayDuration(for: selectedDate, calendar: calendar)

        let accumulator = UsageAccumulator(date: selectedDate, calendar: calendar, record: record)
        var snapshot = accumulator.snapshot(at: capturedAt, calendar: calendar)
        snapshot.capturedAt = capturedAt
        snapshot.elapsedToday = elapsed
        snapshot.activeApplication = nil
        snapshot.activeApplicationDuration = nil
        return snapshot
    }
}

struct ActivityDateNavigation: Equatable {
    var selectedDate: Date
    var selectedDateKey: String
    var isToday: Bool
    var canSelectPreviousDay: Bool
    var canSelectNextDay: Bool

    init(selectedDate: Date, currentDate: Date, calendar: Calendar = .current) {
        let selectedStart = calendar.startOfDay(for: selectedDate)
        let currentStart = calendar.startOfDay(for: currentDate)
        let monthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: currentDate)
        ) ?? currentStart

        self.selectedDate = selectedStart
        self.selectedDateKey = DateKeyFormatter.string(from: selectedStart, calendar: calendar)
        self.isToday = selectedStart == currentStart
        self.canSelectPreviousDay = selectedStart > monthStart
        self.canSelectNextDay = selectedStart < currentStart
    }
}

struct ActivityUsageItem: Identifiable, Equatable {
    var id: String { bundleIdentifier }
    var bundleIdentifier: String
    var displayName: String
    var duration: TimeInterval
}

struct WebsiteUsageItem: Identifiable, Equatable {
    enum Icon: Equatable {
        case domain(String)
        case browser(bundleIdentifier: String)
    }

    var id: String
    var displayName: String
    var duration: TimeInterval
    var icon: Icon
}

struct ActiveApplicationSample: Equatable {
    var bundleIdentifier: String
    var displayName: String
    var applicationURL: URL?
    var websiteDomain: String?
}

struct UsageDayRecord: Codable, Equatable {
    var dateKey: String
    var apps: [UsageEntry]
    var websites: [UsageEntry]
    var longestStretch: TimeInterval
}

struct AppUsageRecord: Equatable {
    var bundleIdentifier: String
    var displayName: String
    var duration: TimeInterval
}

struct WebsiteUsageRecord: Equatable {
    var domain: String
    var duration: TimeInterval
}

struct ActivityTimeConstants {
    static let supportedBrowserBundleIdentifiers: Set<String> = [
        "com.apple.Safari",
        "com.google.Chrome",
        "com.microsoft.edgemac",
        "com.brave.Browser",
        "company.thebrowser.Browser"
    ]
}
