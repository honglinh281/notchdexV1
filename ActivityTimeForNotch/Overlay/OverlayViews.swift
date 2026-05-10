import AppKit
import SwiftUI
import PhosphorSwift

enum PanelMetrics {
    static let canvasSize = CompactOverlayMetrics.canvasSize
    static let compactSize = CompactOverlayMetrics.compactSize
    static let panelSize = CompactOverlayMetrics.expandedSize
    static let bottomMenuHeight = NotchTokens.Size.px48
    static let bodyWidth: CGFloat = 320
    static let activityContentInsetX = NotchTokens.Number.px22
    static let activityContentTop: CGFloat = 38
    static let activityTitleHeight = NotchTokens.Size.px48
    static let activityTitleBodySpacing = NotchTokens.Gap.px24
    static let activityBodySectionSpacing = NotchTokens.Gap.px20
    static let activityStatsSpacing = NotchTokens.Gap.px12
    static let activitySectionTitleSpacing = NotchTokens.Gap.px10
    static let activityRowsSpacing = NotchTokens.Gap.px8
    static let activityRowHeight = NotchTokens.Size.px20
    static let bodyViewportHeight = panelSize.height
        - activityContentTop
        - activityTitleHeight
        - activityTitleBodySpacing
        - bottomMenuHeight
    static let activityBottomFadeHeight = NotchTokens.Number.px28
    static let activityScrollIndicatorHeight: CGFloat = 164
    static let activityScrollIndicatorWidth = NotchTokens.Size.px5
    static let activityScrollIndicatorRight = NotchTokens.Number.px5
    static let activityScrollIndicatorBottom: CGFloat = 65
    static let topMargin: CGFloat = 0
}

struct OverlayRootView: View {
    @ObservedObject var viewModel: ActivityViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let metrics = viewModel.overlayDisplayMetrics

        ZStack(alignment: .top) {
            Color.clear
                .allowsHitTesting(false)

            surface(metrics: metrics)
        }
        .frame(width: metrics.canvasSize.width, height: metrics.canvasSize.height, alignment: .top)
        .ignoresSafeArea()
    }

    private func surface(metrics: OverlayDisplayMetrics) -> some View {
        let state = viewModel.overlayPresentationState
        let baseSurfaceSize = viewModel.surfaceBaseSize(for: state)
        let surfaceSize = viewModel.surfaceSize(for: state, metrics: metrics)
        let radius = viewModel.surfaceCornerRadius(for: state, metrics: metrics)
        let compactTransitionProgress: CGFloat = state == .expanded ? 1 : 0
        let surfaceShape = NotchShoulderedSurfaceShape(
            bottomRadius: radius,
            sideShoulderDepth: CompactOverlayMetrics.sideShoulderDepth * metrics.scale,
            sideShoulderHeight: CompactOverlayMetrics.sideShoulderHeight * metrics.scale
        )

        return ZStack(alignment: .top) {
            Color.black

            Rectangle()
                .fill(Color.black)
                .frame(width: surfaceSize.width, height: max(2, 2 * metrics.scale))
                .allowsHitTesting(false)

            ZStack(alignment: .top) {
                ExpandedOverlayContent(
                    viewModel: viewModel,
                    contentTransition: contentTransition,
                    animateTabChange: animateTabChange
                )
                .opacity(state == .expanded ? 1 : 0)
                .allowsHitTesting(state == .expanded)

                CompactOverlayView(
                    mode: viewModel.compactMode,
                    activitySnapshot: viewModel.liveSnapshot,
                    mediaSnapshot: viewModel.media.snapshot,
                    pomodoroSnapshot: viewModel.pomodoro.snapshot,
                    transitionProgress: compactTransitionProgress,
                    reduceMotion: reduceMotion
                )
                .allowsHitTesting(state == .compact)
            }
            .frame(width: baseSurfaceSize.width, height: baseSurfaceSize.height, alignment: .top)
            .scaleEffect(metrics.scale, anchor: .top)
            .frame(width: surfaceSize.width, height: surfaceSize.height, alignment: .top)
        }
        .frame(width: surfaceSize.width, height: surfaceSize.height)
        .clipShape(surfaceShape)
        .contentShape(surfaceShape)
        .onHover { hovering in
            if hovering {
                viewModel.handleOverlayHoverEntered()
            } else {
                viewModel.handleOverlayHoverExited()
            }
        }
        .onTapGesture {
            guard viewModel.overlayPresentationState == .compact else {
                return
            }

            withAnimation(panelAnimation) {
                viewModel.expandOverlayImmediately()
            }
        }
        .animation(panelAnimation, value: surfaceSize)
        .animation(panelAnimation, value: metrics)
        .animation(contentAnimation, value: state)
    }

    private var contentTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }

        let movesForward = viewModel.activeTab.menuIndex >= viewModel.previousActiveTab.menuIndex
        let insertionEdge: Edge = movesForward ? .trailing : .leading
        let removalEdge: Edge = movesForward ? .leading : .trailing

        return .asymmetric(
            insertion: .move(edge: insertionEdge).combined(with: .opacity),
            removal: .move(edge: removalEdge).combined(with: .opacity)
        )
    }

    private func animateTabChange(_ update: () -> Void) {
        let animation: Animation = reduceMotion
            ? .easeInOut(duration: 0.12)
            : .timingCurve(0.22, 0.82, 0.22, 1, duration: 0.22)
        withAnimation(animation, update)
    }

    private var panelAnimation: Animation {
        if reduceMotion {
            return .easeInOut(duration: CompactOverlayMetrics.contentFadeDuration)
        }

        return .timingCurve(
            0.22,
            0.82,
            0.24,
            1,
            duration: CompactOverlayMetrics.panelMotionDuration
        )
    }

    private var contentAnimation: Animation {
        .easeInOut(duration: reduceMotion ? 0.08 : CompactOverlayMetrics.contentFadeDuration)
    }
}

private struct ExpandedOverlayContent: View {
    @ObservedObject var viewModel: ActivityViewModel
    let contentTransition: AnyTransition
    var animateTabChange: (() -> Void) -> Void

    var body: some View {
        let expandedSize = viewModel.expandedSurfaceBaseSize

        ZStack(alignment: .top) {
            if viewModel.activeTab == .media {
                MediaView(controller: viewModel.media)
                    .transition(contentTransition)
                    .id(OverlayTab.media)
            } else if viewModel.activeTab == .activity {
                ActivityOverlayContent(
                    snapshot: viewModel.snapshot,
                    dateNavigation: viewModel.dateNavigation,
                    onPreviousDay: viewModel.selectPreviousDay,
                    onNextDay: viewModel.selectNextDay
                )
                .transition(contentTransition)
                .id(OverlayTab.activity)
            } else {
                PomodoroView(
                    controller: viewModel.pomodoro,
                    onCancel: {
                        animateTabChange {
                            viewModel.handlePomodoroCancel()
                        }
                    },
                    onMenuVisibilityChange: { isVisible in
                        if isVisible {
                            viewModel.lockOverlayAutoCollapse()
                        } else {
                            viewModel.unlockOverlayAutoCollapse()
                        }
                    }
                )
                .transition(contentTransition)
                .id(OverlayTab.pomodoro)
            }

            BottomMenuView(
                activeTab: viewModel.activeTab,
                width: expandedSize.width,
                onSelect: { tab in
                    animateTabChange {
                        viewModel.selectTab(tab)
                    }
                }
            )
            .frame(width: expandedSize.width, height: PanelMetrics.bottomMenuHeight)
            .position(
                x: expandedSize.width / 2,
                y: OverlayExpandedLayoutMetrics.bottomMenuCenterY(for: expandedSize)
            )
        }
        .frame(width: expandedSize.width, height: expandedSize.height)
    }
}

private struct CompactOverlayView: View {
    let mode: OverlayCompactMode
    let activitySnapshot: UsageSnapshot
    let mediaSnapshot: MediaSnapshot
    let pomodoroSnapshot: PomodoroSnapshot
    let transitionProgress: CGFloat
    let reduceMotion: Bool

    var body: some View {
        switch mode {
        case .media:
            CompactMediaView(
                snapshot: mediaSnapshot,
                isTrackPreview: false,
                transitionProgress: transitionProgress,
                reduceMotion: reduceMotion
            )
        case .mediaTrackPreview:
            CompactMediaView(
                snapshot: mediaSnapshot,
                isTrackPreview: true,
                transitionProgress: transitionProgress,
                reduceMotion: reduceMotion
            )
        case .activity:
            CompactActivityView(
                snapshot: activitySnapshot,
                transitionProgress: transitionProgress,
                reduceMotion: reduceMotion
            )
        case .pomodoro:
            CompactPomodoroView(
                snapshot: pomodoroSnapshot,
                transitionProgress: transitionProgress,
                reduceMotion: reduceMotion
            )
        }
    }
}

private struct CompactMediaView: View {
    let snapshot: MediaSnapshot
    let isTrackPreview: Bool
    let transitionProgress: CGFloat
    let reduceMotion: Bool

    var body: some View {
        if isTrackPreview {
            CompactMediaTrackPreviewView(
                snapshot: snapshot,
                transitionProgress: transitionProgress,
                reduceMotion: reduceMotion
            )
        } else {
            CompactMediaBaseView(
                snapshot: snapshot,
                transitionProgress: transitionProgress,
                reduceMotion: reduceMotion
            )
        }
    }
}

private enum CompactMediaMetrics {
    static let artworkSize: CGFloat = 24
    static let artworkRadius: CGFloat = 4
    static let topRowY: CGFloat = 17
    static let artworkCenterX: CGFloat = 20
    static let waveCenterX: CGFloat = 270
    static let notesFrameSize = CGSize(width: 36, height: 30)
    static let notesCenter = CGPoint(x: 37, y: 2)
    static let contentCenterY: CGFloat = 52
    static let contentHeight: CGFloat = 18
    static let edgeFadeWidth: CGFloat = 53
}

private struct CompactMediaBaseView: View {
    let snapshot: MediaSnapshot
    let transitionProgress: CGFloat
    let reduceMotion: Bool

    var body: some View {
        let offsets = CompactNotchMotionMetrics.offsets(
            progress: transitionProgress,
            width: CompactOverlayMetrics.compactSize.width,
            padding: NotchTokens.Gap.px8,
            iconWidth: CompactMediaMetrics.artworkSize,
            textWidth: CompactMediaMetrics.artworkSize,
            reduceMotion: reduceMotion
        )
        let opacity = CompactMediaOpacity.opacity(for: transitionProgress)

        ZStack(alignment: .topLeading) {
            MediaFloatingNotesView(isPlaying: snapshot.isPlaying, reduceMotion: reduceMotion)
                .frame(width: CompactMediaMetrics.notesFrameSize.width, height: CompactMediaMetrics.notesFrameSize.height)
                .position(x: CompactMediaMetrics.notesCenter.x, y: CompactMediaMetrics.notesCenter.y)
                .offset(x: offsets.leadingX)
                .opacity(opacity)

            CompactMediaArtwork(snapshot: snapshot, size: CompactMediaMetrics.artworkSize)
                .position(x: CompactMediaMetrics.artworkCenterX, y: CompactMediaMetrics.topRowY)
                .offset(x: offsets.leadingX)
                .opacity(opacity)

            MediaSoundWaveView(isPlaying: snapshot.isPlaying, reduceMotion: reduceMotion)
                .frame(width: 24, height: 24)
                .position(x: CompactMediaMetrics.waveCenterX, y: CompactMediaMetrics.topRowY)
                .offset(x: offsets.trailingX)
                .opacity(opacity)
        }
        .frame(width: CompactOverlayMetrics.compactSize.width, height: CompactOverlayMetrics.compactSize.height)
        .background(NotchTokens.Surface.background)
        .animation(compactCenterMotionAnimation, value: transitionProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(snapshot.title), \(snapshot.artist)")
    }

    private var compactCenterMotionAnimation: Animation {
        if reduceMotion {
            return .easeInOut(duration: 0.08)
        }

        return .timingCurve(
            0.22,
            0.82,
            0.24,
            1,
            duration: CompactOverlayMetrics.compactCenterMotionDuration
        )
    }
}

private struct CompactMediaTrackPreviewView: View {
    let snapshot: MediaSnapshot
    let transitionProgress: CGFloat
    let reduceMotion: Bool

    var body: some View {
        let opacity = CompactMediaOpacity.opacity(for: transitionProgress)

        ZStack(alignment: .topLeading) {
            MediaFloatingNotesView(isPlaying: snapshot.isPlaying, reduceMotion: reduceMotion)
                .frame(width: CompactMediaMetrics.notesFrameSize.width, height: CompactMediaMetrics.notesFrameSize.height)
                .position(x: CompactMediaMetrics.notesCenter.x, y: CompactMediaMetrics.notesCenter.y)

            CompactMediaArtwork(snapshot: snapshot, size: CompactMediaMetrics.artworkSize)
                .position(x: CompactMediaMetrics.artworkCenterX, y: CompactMediaMetrics.topRowY)

            MediaSoundWaveView(isPlaying: snapshot.isPlaying, reduceMotion: reduceMotion)
                .frame(width: 24, height: 24)
                .position(x: CompactMediaMetrics.waveCenterX, y: CompactMediaMetrics.topRowY)

            MediaTrackPreviewContent(line: compactLine, reduceMotion: reduceMotion)
                .frame(width: CompactOverlayMetrics.mediaTrackPreviewSize.width, height: CompactMediaMetrics.contentHeight)
                .position(
                    x: (CompactOverlayMetrics.mediaTrackPreviewSize.width / 2) + 0.5,
                    y: CompactMediaMetrics.contentCenterY
                )

            MediaTrackPreviewFadeEdge(leading: true)
                .frame(width: CompactMediaMetrics.edgeFadeWidth, height: CompactMediaMetrics.contentHeight)
                .position(x: CompactMediaMetrics.edgeFadeWidth / 2, y: CompactMediaMetrics.contentCenterY)

            MediaTrackPreviewFadeEdge(leading: false)
                .frame(width: CompactMediaMetrics.edgeFadeWidth, height: CompactMediaMetrics.contentHeight)
                .position(
                    x: CompactOverlayMetrics.mediaTrackPreviewSize.width - (CompactMediaMetrics.edgeFadeWidth / 2),
                    y: CompactMediaMetrics.contentCenterY
                )
        }
        .opacity(opacity)
        .frame(
            width: CompactOverlayMetrics.mediaTrackPreviewSize.width,
            height: CompactOverlayMetrics.mediaTrackPreviewSize.height
        )
        .background(NotchTokens.Surface.background)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Now playing: \(compactLine)")
    }

    private var compactLine: String {
        let title = snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = snapshot.artist.trimmingCharacters(in: .whitespacesAndNewlines)

        if title.isEmpty || title == MediaSnapshot.empty.title {
            return artist
        }
        if artist.isEmpty || artist == MediaSnapshot.empty.artist {
            return title
        }
        return "\(title) • \(artist)"
    }
}

private enum CompactMediaOpacity {
    static func opacity(for transitionProgress: CGFloat) -> CGFloat {
        let clampedProgress = min(max(transitionProgress, 0), 1)
        return pow(1 - clampedProgress, 1.35)
    }
}

private struct CompactMediaArtwork: View {
    let snapshot: MediaSnapshot
    let size: CGFloat

    var body: some View {
        Group {
            if let artworkData = snapshot.artworkData,
               let image = NSImage(data: artworkData) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if let bundleIdentifier = snapshot.bundleIdentifier {
                AppIconView(bundleIdentifier: bundleIdentifier)
            } else {
                RoundedRectangle(cornerRadius: CompactMediaMetrics.artworkRadius, style: .continuous)
                    .fill(NotchTokens.Surface.surface12)
                    .overlay {
                        Ph.musicNotes.fill
                            .color(NotchTokens.Icon.icon64)
                            .frame(width: size * 0.72, height: size * 0.72)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: CompactMediaMetrics.artworkRadius, style: .continuous))
    }
}

private struct MediaSoundWaveView: View {
    let isPlaying: Bool
    let reduceMotion: Bool

    @State private var levels = Self.restingLevels
    private let timer = Timer.publish(every: 0.28, on: .main, in: .common).autoconnect()

    private static let restingLevels: [CGFloat] = [0.32, 0.46, 0.28, 0.66, 0.34, 0.52]
    private static let minimumLevel: CGFloat = 0.24
    private static let maximumLevel: CGFloat = 0.94

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule()
                    .fill(waveGradient)
                    .frame(width: 2, height: max(4, 18 * levels[index]))
            }
        }
        .frame(width: 24, height: 24)
        .onReceive(timer) { _ in
            guard isPlaying, reduceMotion == false else {
                return
            }

            withAnimation(.easeInOut(duration: 0.24)) {
                levels = levels.indices.map { _ in
                    CGFloat.random(in: Self.minimumLevel...Self.maximumLevel)
                }
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing == false {
                reset()
            }
        }
        .onChange(of: reduceMotion) { _, shouldReduceMotion in
            if shouldReduceMotion {
                reset()
            }
        }
    }

    private var waveGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 194.0 / 255.0, green: 13.0 / 255.0, blue: 28.0 / 255.0),
                Color(red: 118.0 / 255.0, green: 130.0 / 255.0, blue: 60.0 / 255.0),
                Color(red: 52.0 / 255.0, green: 199.0 / 255.0, blue: 89.0 / 255.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func reset() {
        withAnimation(.easeInOut(duration: 0.18)) {
            levels = Self.restingLevels
        }
    }
}

private struct MediaFloatingNotesView: View {
    let isPlaying: Bool
    let reduceMotion: Bool

    private let notes = [
        MediaFloatingNote(id: 0, delay: 0.00, startX: 8, startY: 21, deltaX: -2, rise: 15, size: 7, rotation: -14, opacity: 0.92),
        MediaFloatingNote(id: 1, delay: 0.22, startX: 14, startY: 18, deltaX: 3, rise: 18, size: 7.5, rotation: 6, opacity: 0.82),
        MediaFloatingNote(id: 2, delay: 0.42, startX: 20, startY: 21, deltaX: 8, rise: 13, size: 6, rotation: 12, opacity: 0.62),
        MediaFloatingNote(id: 3, delay: 0.68, startX: 25, startY: 17, deltaX: 5, rise: 19, size: 7, rotation: 18, opacity: 0.76)
    ]
    private let cycleDuration: TimeInterval = 1.35

    var body: some View {
        if isPlaying, reduceMotion == false {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate

                ZStack(alignment: .topLeading) {
                    ForEach(notes) { note in
                        let progress = progress(time: time, delay: note.delay)

                        Image(systemName: "music.note")
                            .font(.system(size: note.size, weight: .semibold))
                            .foregroundStyle(NotchTokens.Content.content100.opacity(note.opacity))
                            .rotationEffect(.degrees(note.rotation))
                            .opacity(max(0, 1 - progress))
                            .offset(
                                x: note.startX + (note.deltaX * progress),
                                y: note.startY - (note.rise * progress)
                            )
                    }
                }
            }
        }
    }

    private func progress(time: TimeInterval, delay: TimeInterval) -> CGFloat {
        let shifted = (time + delay).truncatingRemainder(dividingBy: cycleDuration)
        return CGFloat(shifted / cycleDuration)
    }
}

private struct MediaFloatingNote: Identifiable {
    let id: Int
    let delay: TimeInterval
    let startX: CGFloat
    let startY: CGFloat
    let deltaX: CGFloat
    let rise: CGFloat
    let size: CGFloat
    let rotation: Double
    let opacity: Double
}

private struct MediaTrackPreviewContent: View {
    let line: String
    let reduceMotion: Bool

    @State private var contentWidth: CGFloat
    @State private var viewportWidth: CGFloat
    @State private var animate = false

    private let rowHeight: CGFloat = 18
    private let centeredContentHorizontalInset: CGFloat = 40
    private let longContentStartOffset: CGFloat = 53
    private let loopGap: CGFloat = 24
    private let scrollSpeed: CGFloat = 32
    private let scrollPause: Double = 0.9

    init(line: String, reduceMotion: Bool) {
        self.line = line
        self.reduceMotion = reduceMotion
        _contentWidth = State(initialValue: MediaTrackPreviewContentWidth.estimatedWidth(for: line))
        _viewportWidth = State(initialValue: CompactOverlayMetrics.mediaTrackPreviewSize.width)
    }

    private var metrics: MediaTrackPreviewMarqueeMetrics {
        makeMetrics(contentWidth: contentWidth, viewportWidth: viewportWidth)
    }

    private func makeMetrics(contentWidth: CGFloat, viewportWidth: CGFloat) -> MediaTrackPreviewMarqueeMetrics {
        MediaTrackPreviewMarqueeMetrics(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            centeredContentWidth: max(0, viewportWidth - centeredContentHorizontalInset * 2),
            longContentStartOffset: longContentStartOffset,
            loopGap: loopGap,
            scrollSpeed: scrollSpeed,
            minimumDuration: 1.2
        )
    }

    private var animationKey: MediaTrackPreviewMarqueeAnimationKey {
        MediaTrackPreviewMarqueeAnimationKey(
            line: line,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            reduceMotion: reduceMotion
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let currentMetrics = metrics
            let shouldScroll = currentMetrics.needsScrolling && reduceMotion == false

            ZStack(alignment: shouldScroll ? .leading : .center) {
                if shouldScroll {
                    HStack(spacing: loopGap) {
                        measuredRow
                        row
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .offset(x: animate ? currentMetrics.endOffset : currentMetrics.startOffset)
                    .animation(
                        animate
                            ? .linear(duration: currentMetrics.duration)
                                .delay(scrollPause)
                                .repeatForever(autoreverses: false)
                            : .none,
                        value: animate
                    )
                    .frame(width: geometry.size.width, height: rowHeight, alignment: .leading)
                } else {
                    measuredRow
                        .frame(width: geometry.size.width, height: rowHeight, alignment: .center)
                }
            }
            .frame(
                width: geometry.size.width,
                height: rowHeight,
                alignment: shouldScroll ? .leading : .center
            )
            .clipped()
            .onAppear {
                viewportWidth = geometry.size.width
            }
            .onChange(of: geometry.size.width) { _, width in
                viewportWidth = width
            }
            .onChange(of: line) { _, newLine in
                animate = false

                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    contentWidth = MediaTrackPreviewContentWidth.estimatedWidth(for: newLine)
                }
            }
            .onPreferenceChange(MediaTrackPreviewContentSizePreferenceKey.self) { size in
                guard size.width > 0, abs(size.width - contentWidth) > 0.5 else {
                    return
                }

                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    contentWidth = size.width
                }
            }
            .task(id: animationKey) {
                animate = false

                let currentMetrics = makeMetrics(contentWidth: contentWidth, viewportWidth: viewportWidth)
                guard currentMetrics.needsScrolling, reduceMotion == false else {
                    return
                }

                try? await Task.sleep(nanoseconds: 50_000_000)
                guard Task.isCancelled == false else {
                    return
                }
                animate = true
            }
        }
        .frame(height: rowHeight)
    }

    private var measuredRow: some View {
        row
            .background(
                GeometryReader { contentGeometry in
                    Color.clear
                        .preference(
                            key: MediaTrackPreviewContentSizePreferenceKey.self,
                            value: contentGeometry.size
                        )
                }
            )
    }

    private var row: some View {
        HStack(spacing: 4) {
            Image(systemName: "music.note")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(NotchTokens.Content.content64)
                .frame(width: 16, height: 16)

            HStack(spacing: 2) {
                Text("Now playing:")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Color(red: 65.0 / 255.0, green: 217.0 / 255.0, blue: 117.0 / 255.0))
                    .lineLimit(1)

                Text(line)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(NotchTokens.Content.content64)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: rowHeight, alignment: .center)
    }
}

private struct MediaTrackPreviewMarqueeAnimationKey: Equatable {
    let line: String
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let reduceMotion: Bool
}

private struct MediaTrackPreviewContentSizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero

    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

private struct MediaTrackPreviewFadeEdge: View {
    let leading: Bool

    var body: some View {
        LinearGradient(
            colors: leading
                ? [NotchTokens.Surface.background, NotchTokens.Surface.background.opacity(0)]
                : [NotchTokens.Surface.background.opacity(0), NotchTokens.Surface.background],
            startPoint: .leading,
            endPoint: .trailing
        )
        .allowsHitTesting(false)
    }
}

private struct CompactActivityView: View {
    let snapshot: UsageSnapshot
    let transitionProgress: CGFloat
    let reduceMotion: Bool

    var body: some View {
        CompactNotchRow(
            accessibilityLabel: ActivityCompactTimeFormatter.usage(compactDuration),
            transitionProgress: transitionProgress,
            reduceMotion: reduceMotion
        ) {
            CompactActivityIcon(snapshot: snapshot)
        } trailingContent: {
            CompactNotchText(ActivityCompactTimeFormatter.usage(compactDuration))
        }
    }

    private var compactDuration: TimeInterval {
        if snapshot.activeApplication != nil {
            return snapshot.activeApplicationDuration ?? 0
        }

        return snapshot.appItems.first?.duration ?? 0
    }
}

private struct CompactPomodoroView: View {
    let snapshot: PomodoroSnapshot
    let transitionProgress: CGFloat
    let reduceMotion: Bool

    var body: some View {
        CompactNotchRow(
            accessibilityLabel: PomodoroCompactTimeFormatter.clock(snapshot.formattedTime),
            transitionProgress: transitionProgress,
            reduceMotion: reduceMotion,
            trailingWidthHint: CompactSlidingPomodoroTimerText.width
        ) {
            pomodoroIcon
        } trailingContent: {
            CompactSlidingPomodoroTimerText(value: snapshot.formattedTime)
        }
    }

    @ViewBuilder
    private var pomodoroIcon: some View {
        switch PomodoroCompactIconModel.icon(for: snapshot.phase) {
        case .timer:
            Ph.timer.fill
                .color(NotchTokens.Icon.icon100)
        case .coffee:
            Ph.coffee.fill
                .color(NotchTokens.Icon.icon100)
        }
    }
}

private struct CompactNotchRow<LeadingIcon: View, TrailingContent: View>: View {
    let accessibilityLabel: String
    let transitionProgress: CGFloat
    let reduceMotion: Bool
    let trailingWidthHint: CGFloat?
    let leadingIcon: () -> LeadingIcon
    let trailingContent: () -> TrailingContent
    @State private var trailingWidth: CGFloat = 0

    init(
        accessibilityLabel: String,
        transitionProgress: CGFloat,
        reduceMotion: Bool,
        trailingWidthHint: CGFloat? = nil,
        @ViewBuilder leadingIcon: @escaping () -> LeadingIcon,
        @ViewBuilder trailingContent: @escaping () -> TrailingContent
    ) {
        self.accessibilityLabel = accessibilityLabel
        self.transitionProgress = transitionProgress
        self.reduceMotion = reduceMotion
        self.trailingWidthHint = trailingWidthHint
        self.leadingIcon = leadingIcon
        self.trailingContent = trailingContent
    }

    var body: some View {
        let measuredTrailingWidth = max(trailingWidth, trailingWidthHint ?? 1)
        let offsets = CompactNotchMotionMetrics.offsets(
            progress: transitionProgress,
            width: PanelMetrics.compactSize.width,
            padding: NotchTokens.Gap.px8,
            iconWidth: NotchTokens.IconSize.px20,
            textWidth: measuredTrailingWidth,
            reduceMotion: reduceMotion
        )
        let clampedProgress = min(max(transitionProgress, 0), 1)
        let itemOpacity = pow(1 - clampedProgress, 1.35)

        ZStack(alignment: .topLeading) {
            leadingIcon()
                .frame(width: NotchTokens.IconSize.px20, height: NotchTokens.IconSize.px20)
                .position(
                    x: NotchTokens.Gap.px8 + (NotchTokens.IconSize.px20 / 2),
                    y: PanelMetrics.compactSize.height / 2
                )
                .offset(x: offsets.leadingX)
                .opacity(itemOpacity)

            trailingContent()
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: CompactNotchTrailingWidthPreferenceKey.self,
                            value: proxy.size.width
                        )
                    }
                }
                .position(
                    x: PanelMetrics.compactSize.width - NotchTokens.Gap.px8 - (measuredTrailingWidth / 2),
                    y: PanelMetrics.compactSize.height / 2
                )
                .offset(x: offsets.trailingX)
                .opacity(itemOpacity)
        }
        .frame(width: PanelMetrics.compactSize.width, height: PanelMetrics.compactSize.height)
        .background(NotchTokens.Surface.background)
        .onPreferenceChange(CompactNotchTrailingWidthPreferenceKey.self) { value in
            trailingWidth = value
        }
        .animation(compactCenterMotionAnimation, value: transitionProgress)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var compactCenterMotionAnimation: Animation {
        if reduceMotion {
            return .easeInOut(duration: 0.08)
        }

        return .timingCurve(
            0.22,
            0.82,
            0.24,
            1,
            duration: CompactOverlayMetrics.compactCenterMotionDuration
        )
    }
}

private struct CompactNotchText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .regular))
            .tracking(-0.36)
            .foregroundStyle(NotchTokens.Content.content100)
            .lineLimit(1)
            .truncationMode(.tail)
            .minimumScaleFactor(0.82)
            .fixedSize(horizontal: true, vertical: false)
    }
}

private struct CompactSlidingPomodoroTimerText: View {
    static let width: CGFloat = 58

    let value: String

    private var parts: PomodoroCompactClockParts {
        PomodoroCompactClockParts(value: value)
    }

    var body: some View {
        HStack(spacing: 0) {
            if let minutes = parts.minutes {
                CompactSlidingNumber(value: minutes)
                CompactNotchText("m")
            }

            if let seconds = parts.seconds {
                CompactSlidingNumber(value: seconds)
                CompactNotchText("s")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(width: Self.width, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PomodoroCompactTimeFormatter.clock(value))
    }
}

private struct CompactSlidingNumber: View {
    let value: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previousValue: Int
    @State private var slots: [CompactSlidingNumberSlot]

    init(value: Int) {
        self.value = value
        _previousValue = State(initialValue: value)
        _slots = State(initialValue: Self.initialSlots(for: value))
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(slots) { slot in
                ZStack {
                    CompactNotchText(String(slot.character))
                        .id(slot.identity)
                        .transition(
                            AnyTransition.asymmetric(
                                insertion: .move(edge: .bottom),
                                removal: .move(edge: .top)
                            )
                        )
                }
                .frame(width: 7, height: 15)
                .clipped()
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .clipped()
        .onChange(of: value) { _, newValue in
            updateSlots(for: newValue)
        }
    }

    private func updateSlots(for newValue: Int) {
        guard previousValue != newValue else {
            return
        }

        let nextCharacters = Self.characters(for: newValue)
        let previousCharacters = Self.characters(for: previousValue)
        let nextSlots = nextCharacters.enumerated().map { index, character in
            let previousSlot = slots.first { $0.id == index }
            let didChange = previousCharacters.indices.contains(index) == false ||
                previousCharacters[index] != character

            return CompactSlidingNumberSlot(
                id: index,
                character: character,
                identity: (previousSlot?.identity ?? 0) + (didChange ? 1 : 0)
            )
        }

        previousValue = newValue

        guard reduceMotion == false else {
            slots = nextSlots
            return
        }

        withAnimation(.timingCurve(0.25, 0.78, 0.28, 1, duration: 0.32)) {
            slots = nextSlots
        }
    }

    private static func initialSlots(for value: Int) -> [CompactSlidingNumberSlot] {
        characters(for: value).enumerated().map { index, character in
            CompactSlidingNumberSlot(id: index, character: character, identity: 0)
        }
    }

    private static func characters(for value: Int) -> [Character] {
        Array(String(max(0, value)))
    }
}

private struct CompactSlidingNumberSlot: Identifiable, Equatable {
    let id: Int
    var character: Character
    var identity: Int
}

private struct PomodoroCompactClockParts: Equatable {
    let minutes: Int?
    let seconds: Int?

    init(value: String) {
        let digits = PomodoroClockDigits.from(value)
        let minuteValue = Int(String(digits.minutes)) ?? 0
        let secondValue = Int(String(digits.seconds)) ?? 0
        let totalSeconds = max(0, (minuteValue * 60) + secondValue)

        if totalSeconds == 0 {
            self.minutes = nil
            self.seconds = 0
        } else if minuteValue > 0, secondValue > 0 {
            self.minutes = minuteValue
            self.seconds = secondValue
        } else if minuteValue > 0 {
            self.minutes = minuteValue
            self.seconds = nil
        } else {
            self.minutes = nil
            self.seconds = secondValue
        }
    }
}

private struct CompactNotchTrailingWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct CompactActivityIcon: View {
    let snapshot: UsageSnapshot

    var body: some View {
        if let activeApplication = snapshot.activeApplication {
            AppIconView(
                bundleIdentifier: activeApplication.bundleIdentifier,
                applicationURL: activeApplication.applicationURL
            )
            .frame(width: 20, height: 20)
        } else if let firstApp = snapshot.appItems.first {
            AppIconView(bundleIdentifier: firstApp.bundleIdentifier)
                .frame(width: 20, height: 20)
        } else {
            Ph.lightning.fill
                .color(.white)
                .frame(width: 20, height: 20)
        }
    }
}

private struct ActivityOverlayContent: View {
    let snapshot: UsageSnapshot
    let dateNavigation: ActivityDateNavigation
    var onPreviousDay: () -> Void
    var onNextDay: () -> Void
    @State private var scrollOffset: CGFloat = 0
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                HeaderView(
                    snapshot: snapshot,
                    dateNavigation: dateNavigation,
                    onPreviousDay: onPreviousDay,
                    onNextDay: onNextDay
                )
                .padding(.top, PanelMetrics.activityContentTop)
                .padding(.horizontal, PanelMetrics.activityContentInsetX)

                ActivityBodyView(
                    snapshot: snapshot,
                    scrollOffset: $scrollOffset,
                    contentHeight: $contentHeight
                )
                .padding(.top, PanelMetrics.activityTitleBodySpacing)
                .padding(.horizontal, PanelMetrics.activityContentInsetX)

                Spacer(minLength: 0)
            }
            .frame(width: PanelMetrics.panelSize.width, height: PanelMetrics.panelSize.height, alignment: .top)

            ActivityBottomFade()
                .frame(width: PanelMetrics.panelSize.width, height: PanelMetrics.activityBottomFadeHeight)
                .position(
                    x: PanelMetrics.panelSize.width / 2,
                    y: PanelMetrics.panelSize.height
                        - PanelMetrics.bottomMenuHeight
                        - (PanelMetrics.activityBottomFadeHeight / 2)
                )
                .allowsHitTesting(false)

            ActivityScrollIndicator(
                viewportHeight: PanelMetrics.bodyViewportHeight,
                contentHeight: contentHeight,
                scrollOffset: scrollOffset
            )
            .frame(
                width: PanelMetrics.activityScrollIndicatorWidth,
                height: PanelMetrics.activityScrollIndicatorHeight
            )
            .position(
                x: PanelMetrics.panelSize.width
                    - PanelMetrics.activityScrollIndicatorRight
                    - (PanelMetrics.activityScrollIndicatorWidth / 2),
                y: PanelMetrics.panelSize.height
                    - PanelMetrics.activityScrollIndicatorBottom
                    - (PanelMetrics.activityScrollIndicatorHeight / 2)
            )
            .allowsHitTesting(false)
        }
    }
}

private struct ActivityBottomFade: View {
    var body: some View {
        LinearGradient(
            colors: [
                NotchTokens.Surface.background.opacity(NotchTokens.Opacity.opacity0),
                NotchTokens.Surface.background
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private struct HeaderView: View {
    let snapshot: UsageSnapshot
    let dateNavigation: ActivityDateNavigation
    var onPreviousDay: () -> Void
    var onNextDay: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: NotchTokens.Gap.px14) {
            ActivityCalendarIcon(date: snapshot.capturedAt)
                .frame(width: NotchTokens.Size.px48, height: NotchTokens.Size.px48)

            VStack(alignment: .leading, spacing: NotchTokens.Gap.px2) {
                Text("Activity Time")
                    .font(.system(size: 16, weight: .medium))
                    .tracking(-0.16)
                    .foregroundStyle(NotchTokens.Content.content100)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.system(size: 13, weight: .regular))
                    .tracking(-0.13)
                    .foregroundStyle(NotchTokens.Content.content64)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ActivityDateControls(
                canSelectPreviousDay: dateNavigation.canSelectPreviousDay,
                canSelectNextDay: dateNavigation.canSelectNextDay,
                onPreviousDay: onPreviousDay,
                onNextDay: onNextDay
            )
            .frame(width: NotchTokens.Size.px20, height: NotchTokens.Size.px48)
        }
        .frame(width: PanelMetrics.bodyWidth, height: PanelMetrics.activityTitleHeight)
    }

    private var subtitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE MMM d"
        let dateText = formatter.string(from: snapshot.capturedAt)
        return dateNavigation.isToday ? "Today · \(dateText)" : dateText
    }
}

private struct ActivityCalendarIcon: View {
    let date: Date

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: NotchTokens.Radius.px12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            NotchTokens.Surface.surface100,
                            Color(red: 0.93, green: 0.93, blue: 0.93)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: NotchTokens.Radius.px12, style: .continuous)
                        .stroke(NotchTokens.Border.border16, lineWidth: NotchTokens.Stroke.px1)
                }

            Text(weekdayText)
                .font(.system(size: 9, weight: .semibold))
                .tracking(-0.09)
                .foregroundStyle(Color(red: 1, green: 0.22, blue: 0.24))
                .frame(width: NotchTokens.Size.px48, height: 11)
                .position(x: NotchTokens.Size.px24, y: 12)

            Text(dayText)
                .font(.system(size: 29, weight: .light))
                .tracking(-0.29)
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            NotchTokens.Content.contentInvert,
                            NotchTokens.Content.contentInvert.opacity(0.75)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: NotchTokens.Size.px48, height: 32)
                .position(x: NotchTokens.Size.px24, y: 31)
        }
        .frame(width: NotchTokens.Size.px48, height: NotchTokens.Size.px48)
    }

    private var weekdayText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    private var dayText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }
}

private struct ActivityDateControls: View {
    let canSelectPreviousDay: Bool
    let canSelectNextDay: Bool
    var onPreviousDay: () -> Void
    var onNextDay: () -> Void

    var body: some View {
        VStack(spacing: NotchTokens.Gap.px4) {
            ActivityDateButton(
                icon: .caretUp,
                isEnabled: canSelectPreviousDay,
                action: onPreviousDay
            )

            ActivityDateButton(
                icon: .caretDown,
                isEnabled: canSelectNextDay,
                action: onNextDay
            )
        }
        .frame(width: NotchTokens.Size.px20, height: NotchTokens.Size.px48)
    }
}

private struct ActivityDateButton: View {
    let icon: Ph
    let isEnabled: Bool
    var action: () -> Void

    var body: some View {
        Button {
            guard isEnabled else {
                return
            }
            action()
        } label: {
            icon.bold
                .color(NotchTokens.Icon.icon100)
                .opacity(isEnabled ? NotchTokens.Opacity.opacity100 : NotchTokens.Opacity.opacity32)
                .frame(width: NotchTokens.IconSize.px14, height: NotchTokens.IconSize.px14)
                .frame(width: NotchTokens.Size.px20, height: NotchTokens.Size.px18)
                .background(NotchTokens.Surface.surface12)
                .clipShape(RoundedRectangle(cornerRadius: NotchTokens.Radius.px6, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .allowsHitTesting(isEnabled)
    }
}

private struct ActivityBodyView: View {
    let snapshot: UsageSnapshot
    @Binding var scrollOffset: CGFloat
    @Binding var contentHeight: CGFloat

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: PanelMetrics.activityBodySectionSpacing) {
                TimeStatsView(snapshot: snapshot)

                ActivitySectionView(
                    title: "Apps",
                    rows: snapshot.appItems.map(ActivityRow.app),
                    totalUsage: snapshot.totalUsage
                )

                ActivitySectionView(
                    title: "Websites",
                    rows: snapshot.websiteItems.map(ActivityRow.website),
                    totalUsage: snapshot.totalUsage
                )
            }
            .background(ContentHeightReader())
            .background(alignment: .top) {
                ScrollOffsetReader()
            }
        }
        .coordinateSpace(name: ScrollPreferenceKey.coordinateSpaceName)
        .frame(width: PanelMetrics.bodyWidth, height: PanelMetrics.bodyViewportHeight, alignment: .top)
        .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
            scrollOffset = max(0, -value)
        }
        .onPreferenceChange(ContentHeightPreferenceKey.self) { value in
            contentHeight = value
        }
    }
}

private struct ActivityScrollIndicator: View {
    let viewportHeight: CGFloat
    let contentHeight: CGFloat
    let scrollOffset: CGFloat

    var body: some View {
        GeometryReader { proxy in
            if contentHeight > viewportHeight {
                Capsule()
                    .fill(NotchTokens.Surface.surface40)
                    .frame(width: PanelMetrics.activityScrollIndicatorWidth, height: thumbHeight)
                    .offset(y: thumbOffset(in: proxy.size.height))
            }
        }
        .allowsHitTesting(false)
    }

    private var thumbHeight: CGFloat {
        let ratio = viewportHeight / max(contentHeight, 1)
        return min(
            max(PanelMetrics.activityScrollIndicatorHeight * ratio, 36),
            PanelMetrics.activityScrollIndicatorHeight
        )
    }

    private func thumbOffset(in trackHeight: CGFloat) -> CGFloat {
        let maxScroll = max(contentHeight - viewportHeight, 1)
        let maxOffset = max(trackHeight - thumbHeight, 0)
        return maxOffset * min(max(scrollOffset / maxScroll, 0), 1)
    }
}

private enum ScrollPreferenceKey {
    static let coordinateSpaceName = "ActivityBodyScroll"
}

private struct ScrollOffsetReader: View {
    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: ScrollOffsetPreferenceKey.self,
                value: proxy.frame(in: .named(ScrollPreferenceKey.coordinateSpaceName)).minY
            )
        }
        .frame(height: 0)
    }
}

private struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct ContentHeightReader: View {
    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: ContentHeightPreferenceKey.self,
                value: proxy.size.height
            )
        }
    }
}

private struct ContentHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct TimeStatsView: View {
    let snapshot: UsageSnapshot

    var body: some View {
        VStack(spacing: PanelMetrics.activityStatsSpacing) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(NotchTokens.Surface.surface20)
                    Capsule()
                        .fill(NotchTokens.Surface.surface100)
                        .frame(width: proxy.size.width * ActivityMetrics.progress(value: snapshot.totalUsage, total: snapshot.elapsedToday))
                }
            }
            .frame(height: NotchTokens.Size.px8)

            VStack(spacing: PanelMetrics.activityRowsSpacing) {
                StatLine(title: "Total usage time", value: ActivityDurationFormatter.short(snapshot.totalUsage))
                StatLine(title: "Longest stretch", value: ActivityDurationFormatter.short(snapshot.longestStretch))
            }
        }
    }
}

private struct StatLine: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            HStack(spacing: NotchTokens.Gap.px5) {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.66, green: 0.58, blue: 1.00),
                                Color(red: 0.40, green: 0.26, blue: 0.95)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: NotchTokens.Size.px10, height: NotchTokens.Size.px10)

                Text(title)
                    .activityCaption(color: NotchTokens.Content.content64)
            }

            Spacer(minLength: NotchTokens.Gap.px8)

            Text(value)
                .activityCaption(color: NotchTokens.Content.content100)
        }
        .frame(height: NotchTokens.Size.px16)
    }
}

private enum ActivityRow: Identifiable {
    case app(ActivityUsageItem)
    case website(WebsiteUsageItem)

    var id: String {
        switch self {
        case .app(let item):
            return item.id
        case .website(let item):
            return item.id
        }
    }

    var title: String {
        switch self {
        case .app(let item):
            return item.displayName
        case .website(let item):
            return item.displayName
        }
    }

    var duration: TimeInterval {
        switch self {
        case .app(let item):
            return item.duration
        case .website(let item):
            return item.duration
        }
    }
}

private struct ActivitySectionView: View {
    let title: String
    let rows: [ActivityRow]
    let totalUsage: TimeInterval

    var body: some View {
        VStack(alignment: .leading, spacing: PanelMetrics.activitySectionTitleSpacing) {
            Text(title)
                .activityCaption(color: NotchTokens.Content.content32)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: PanelMetrics.activityRowsSpacing) {
                if rows.isEmpty {
                    ActivityEmptyRow()
                } else {
                    ForEach(rows) { row in
                        ActivityItemView(row: row, totalUsage: totalUsage)
                    }
                }
            }
        }
    }
}

private struct ActivityItemView: View {
    let row: ActivityRow
    let totalUsage: TimeInterval

    var body: some View {
        HStack(spacing: NotchTokens.Gap.px8) {
            icon
                .frame(width: NotchTokens.Size.px20, height: NotchTokens.Size.px20)

            Text(row.title)
                .activityCaption(color: NotchTokens.Content.content100)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: NotchTokens.Gap.px8)

            Text(ActivityDurationFormatter.short(row.duration))
                .activityCaption(color: NotchTokens.Content.content64)
                .lineLimit(1)
        }
        .frame(height: PanelMetrics.activityRowHeight)
        .background(alignment: .leading) {
            GeometryReader { proxy in
                RoundedRectangle(cornerRadius: NotchTokens.Radius.px6, style: .continuous)
                    .fill(NotchTokens.Surface.surface8)
                    .frame(
                        width: ActivityMetrics.skeletonWidth(
                            itemDuration: row.duration,
                            totalUsage: totalUsage,
                            availableWidth: max(proxy.size.width - 100, 0)
                        ),
                        height: PanelMetrics.activityRowHeight
                    )
                    .offset(x: NotchTokens.Number.px24)
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch row {
        case .app(let item):
            AppIconView(bundleIdentifier: item.bundleIdentifier)
        case .website(let item):
            WebsiteIconView(item: item)
        }
    }
}

private struct ActivityEmptyRow: View {
    var body: some View {
        HStack(spacing: NotchTokens.Gap.px8) {
            Image(systemName: "hourglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NotchTokens.Content.content32)
                .frame(width: NotchTokens.Size.px20, height: NotchTokens.Size.px20)

            Text("Waiting for activity")
                .activityCaption(color: NotchTokens.Content.content48)

            Spacer()

            Text("0m")
                .activityCaption(color: NotchTokens.Content.content32)
        }
        .frame(height: PanelMetrics.activityRowHeight)
    }
}

struct AppIconView: View {
    let bundleIdentifier: String
    var applicationURL: URL? = nil

    var body: some View {
        if let image = appIcon {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: NotchTokens.Radius.px4, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: NotchTokens.Radius.px4, style: .continuous)
                .fill(NotchTokens.Surface.surface16)
                .overlay {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NotchTokens.Content.content80)
                }
        }
    }

    private var appIcon: NSImage? {
        if let applicationURL {
            let image = NSWorkspace.shared.icon(forFile: applicationURL.path)
            image.size = NSSize(width: 20, height: 20)
            return image
        }

        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            let image = NSWorkspace.shared.icon(forFile: appURL.path)
            image.size = NSSize(width: 20, height: 20)
            return image
        }

        return nil
    }
}

private struct WebsiteIconView: View {
    let item: WebsiteUsageItem

    var body: some View {
        switch item.icon {
        case .browser(let bundleIdentifier):
            AppIconView(bundleIdentifier: bundleIdentifier)
        case .domain(let domain):
            RoundedRectangle(cornerRadius: NotchTokens.Radius.px4, style: .continuous)
                .fill(iconColor(for: domain))
                .overlay {
                    Text(String(domain.prefix(1)).uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(NotchTokens.Content.content100)
                }
        }
    }

    private func iconColor(for domain: String) -> Color {
        if domain.contains("youtube") {
            return Color(red: 1, green: 0, blue: 0)
        }
        if domain.contains("facebook") {
            return Color(red: 0.09, green: 0.35, blue: 0.92)
        }
        if domain == "x.com" || domain.contains("twitter") {
            return .black
        }
        if domain.contains("tiktok") {
            return Color(red: 0.06, green: 0.06, blue: 0.08)
        }
        return Color(red: 0.35, green: 0.35, blue: 0.40)
    }
}

private struct BottomMenuView: View {
    let activeTab: OverlayTab
    var width: CGFloat = PanelMetrics.panelSize.width
    var onSelect: (OverlayTab) -> Void

    private let items: [BottomMenuItem] = [
        BottomMenuItem(icon: .musicNotes, tab: .media),
        BottomMenuItem(icon: .lightning, tab: .activity),
        BottomMenuItem(icon: .timer, tab: .pomodoro),
        BottomMenuItem(icon: .eye, tab: nil),
        BottomMenuItem(icon: .gear, tab: nil)
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                menuItem(item)
            }
        }
        .frame(width: width, height: PanelMetrics.bottomMenuHeight)
        .background(NotchTokens.Surface.menu)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(NotchTokens.Border.border6)
                .frame(height: NotchTokens.Stroke.px1)
        }
        .animation(.easeInOut(duration: 0.16), value: activeTab)
    }

    @ViewBuilder
    private func menuItem(_ item: BottomMenuItem) -> some View {
        if let tab = item.tab {
            Button {
                onSelect(tab)
            } label: {
                menuIcon(item)
                    .frame(width: itemWidth, height: PanelMetrics.bottomMenuHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            menuIcon(item)
                .frame(width: itemWidth, height: PanelMetrics.bottomMenuHeight)
                .allowsHitTesting(false)
        }
    }

    private func menuIcon(_ item: BottomMenuItem) -> some View {
        item.icon.fill
            .color(NotchTokens.Icon.icon100)
            .opacity(item.tab == activeTab ? 1 : 0.36)
            .frame(width: NotchTokens.IconSize.px22, height: NotchTokens.IconSize.px22)
    }

    private var itemWidth: CGFloat {
        width / CGFloat(items.count)
    }
}

private struct BottomMenuItem: Identifiable {
    let icon: Ph
    let tab: OverlayTab?

    var id: String {
        icon.rawValue
    }
}

private extension Text {
    func activityCaption(color: Color) -> some View {
        self
            .font(.system(size: 13, weight: .regular))
            .tracking(-0.13)
            .foregroundStyle(color)
    }
}

struct NotchShoulderedSurfaceShape: InsettableShape {
    var bottomRadius: CGFloat
    var sideShoulderDepth: CGFloat
    var sideShoulderHeight: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        let geometry = NotchShoulderedSurfaceGeometry(
            bottomRadius: bottomRadius,
            sideShoulderDepth: sideShoulderDepth,
            sideShoulderHeight: sideShoulderHeight
        )
        .resolved(in: rect)
        var path = Path()

        path.move(to: geometry.topLeft)
        path.addLine(to: geometry.topRight)
        path.addQuadCurve(
            to: geometry.rightShoulderEnd,
            control: CGPoint(x: geometry.rightBodyX, y: geometry.rect.minY)
        )
        path.addLine(to: geometry.rightBottomEdgeStart)
        path.addQuadCurve(
            to: geometry.rightBottomArcEnd,
            control: CGPoint(x: geometry.rightBodyX, y: geometry.rect.maxY)
        )
        path.addLine(to: geometry.leftBottomArcStart)
        path.addQuadCurve(
            to: geometry.leftBottomEdgeEnd,
            control: CGPoint(x: geometry.leftBodyX, y: geometry.rect.maxY)
        )
        path.addLine(to: geometry.leftShoulderEnd)
        path.addQuadCurve(
            to: geometry.topLeft,
            control: CGPoint(x: geometry.leftBodyX, y: geometry.rect.minY)
        )
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> NotchShoulderedSurfaceShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}
