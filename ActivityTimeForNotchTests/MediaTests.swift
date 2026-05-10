import XCTest

final class MediaTests: XCTestCase {
    func testMediaExpandedSizesAndBottomMenuPosition() {
        XCTAssertEqual(MediaPanelMetrics.defaultSize, CGSize(width: 364, height: 250))
        XCTAssertEqual(MediaPanelMetrics.lyricsSize, CGSize(width: 364, height: 365))
        XCTAssertEqual(
            OverlayExpandedLayoutMetrics.bottomMenuCenterY(for: MediaPanelMetrics.defaultSize),
            226
        )
        XCTAssertEqual(
            OverlayExpandedLayoutMetrics.bottomMenuCenterY(for: MediaPanelMetrics.lyricsSize),
            341
        )
    }

    func testOverlayTabOrderForMediaActivityPomodoro() {
        XCTAssertLessThan(OverlayTab.media.menuIndex, OverlayTab.activity.menuIndex)
        XCTAssertLessThan(OverlayTab.activity.menuIndex, OverlayTab.pomodoro.menuIndex)
    }

    func testMediaTimeFormatter() {
        XCTAssertEqual(MediaTimeFormatter.string(from: 0), "0:00")
        XCTAssertEqual(MediaTimeFormatter.string(from: 50), "0:50")
        XCTAssertEqual(MediaTimeFormatter.string(from: 214), "3:34")
        XCTAssertEqual(MediaTimeFormatter.string(from: -1), "0:00")
        XCTAssertEqual(MediaTimeFormatter.string(from: .infinity), "0:00")
    }

    func testMediaTrackChangeGateSkipsFirstPlayableTrackThenEmitsSubsequentChanges() {
        var gate = MediaTrackChangeGate()

        XCTAssertFalse(gate.shouldEmitTrackChange(for: mediaState(title: "First", artist: "Artist", isPlaying: true)))
        XCTAssertTrue(gate.hasObservedPlayableTrack)

        XCTAssertFalse(gate.shouldEmitTrackChange(for: mediaState(title: "First", artist: "Artist", isPlaying: true)))
        XCTAssertTrue(gate.shouldEmitTrackChange(for: mediaState(title: "Second", artist: "Artist", isPlaying: true)))
        XCTAssertTrue(gate.shouldEmitTrackChange(for: mediaState(title: "Second", artist: "Artist", isPlaying: true, artworkData: Data([1]))))
    }

    func testMediaTrackChangeGateIgnoresPausedOrIncompleteMetadata() {
        var gate = MediaTrackChangeGate()

        XCTAssertFalse(gate.shouldEmitTrackChange(for: mediaState(title: "Paused", artist: "Artist", isPlaying: false)))
        XCTAssertFalse(gate.hasObservedPlayableTrack)
        XCTAssertFalse(gate.shouldEmitTrackChange(for: mediaState(title: "", artist: "Artist", isPlaying: true)))
        XCTAssertFalse(gate.hasObservedPlayableTrack)
        XCTAssertFalse(gate.shouldEmitTrackChange(for: mediaState(title: "Track", artist: "", isPlaying: true)))
        XCTAssertFalse(gate.hasObservedPlayableTrack)
    }

    @MainActor
    func testCompactModeResolverPrioritizesPomodoroThenMediaThenActivity() {
        let playing = MediaSnapshot.make(
            from: mediaState(title: "Track", artist: "Artist", isPlaying: true),
            isLyricsVisible: false,
            canSeek: false,
            at: Date(timeIntervalSince1970: 1_000)
        )
        let stopped = MediaSnapshot.make(
            from: mediaState(title: "Track", artist: "Artist", isPlaying: false),
            isLyricsVisible: false,
            canSeek: false,
            at: Date(timeIntervalSince1970: 1_000)
        )

        XCTAssertEqual(
            ActivityViewModel.resolveCompactMode(
                pomodoroPhase: .focus,
                mediaSnapshot: playing,
                isMediaTrackPreviewVisible: true
            ),
            .pomodoro
        )
        XCTAssertEqual(
            ActivityViewModel.resolveCompactMode(
                pomodoroPhase: .breakPhase,
                mediaSnapshot: playing,
                isMediaTrackPreviewVisible: true
            ),
            .pomodoro
        )
        XCTAssertEqual(
            ActivityViewModel.resolveCompactMode(
                pomodoroPhase: .completed,
                mediaSnapshot: playing,
                isMediaTrackPreviewVisible: true
            ),
            .mediaTrackPreview
        )
        XCTAssertEqual(
            ActivityViewModel.resolveCompactMode(
                pomodoroPhase: .idle,
                mediaSnapshot: playing,
                isMediaTrackPreviewVisible: false
            ),
            .media
        )
        XCTAssertEqual(
            ActivityViewModel.resolveCompactMode(
                pomodoroPhase: .idle,
                mediaSnapshot: stopped,
                isMediaTrackPreviewVisible: true
            ),
            .activity
        )
    }

    @MainActor
    func testMediaTrackPreviewDoesNotShowWhileExpandedOnMediaTab() {
        let playing = MediaSnapshot.make(
            from: mediaState(title: "Track", artist: "Artist", isPlaying: true),
            isLyricsVisible: false,
            canSeek: false,
            at: Date(timeIntervalSince1970: 1_000)
        )

        XCTAssertFalse(
            ActivityViewModel.shouldShowMediaTrackPreview(
                overlayPresentationState: .expanded,
                activeTab: .media,
                mediaSnapshot: playing,
                pomodoroPhase: .idle
            )
        )
        XCTAssertTrue(
            ActivityViewModel.shouldShowMediaTrackPreview(
                overlayPresentationState: .expanded,
                activeTab: .activity,
                mediaSnapshot: playing,
                pomodoroPhase: .idle
            )
        )
        XCTAssertTrue(
            ActivityViewModel.shouldShowMediaTrackPreview(
                overlayPresentationState: .compact,
                activeTab: .media,
                mediaSnapshot: playing,
                pomodoroPhase: .idle
            )
        )
    }

    func testCompactMediaMetrics() {
        XCTAssertEqual(CompactOverlayMetrics.compactSize, CGSize(width: 290, height: 34))
        XCTAssertEqual(CompactOverlayMetrics.mediaTrackPreviewSize, CGSize(width: 290, height: 71))
        XCTAssertEqual(OverlayCompactMode.media.cornerRadius, 8)
        XCTAssertEqual(OverlayCompactMode.mediaTrackPreview.cornerRadius, 16)
        XCTAssertEqual(OverlayCompactMode.media.surfaceSize(in: .base), CGSize(width: 290, height: 34))
        XCTAssertEqual(OverlayCompactMode.mediaTrackPreview.surfaceSize(in: .base), CGSize(width: 290, height: 71))

        let hardwareMetrics = OverlayDisplayMetrics(scale: 1, hardwareNotchSize: CGSize(width: 310, height: 90))
        XCTAssertEqual(OverlayCompactMode.media.surfaceSize(in: hardwareMetrics), CGSize(width: 310, height: 92))
        XCTAssertEqual(OverlayCompactMode.mediaTrackPreview.surfaceSize(in: hardwareMetrics), CGSize(width: 310, height: 92))
    }

    func testMediaTrackPreviewMarqueeMetrics() {
        let short = MediaTrackPreviewMarqueeMetrics(
            contentWidth: 180,
            viewportWidth: CompactOverlayMetrics.mediaTrackPreviewSize.width
        )
        XCTAssertFalse(short.needsScrolling)
        XCTAssertEqual(short.startOffset, 0)
        XCTAssertEqual(short.endOffset, 0)

        let long = MediaTrackPreviewMarqueeMetrics(
            contentWidth: 260,
            viewportWidth: CompactOverlayMetrics.mediaTrackPreviewSize.width
        )
        XCTAssertTrue(long.needsScrolling)
        XCTAssertEqual(long.startOffset, 53)
        XCTAssertEqual(long.travelDistance, 284)
        XCTAssertEqual(long.endOffset, -231)
    }

    func testEstimatedPlaybackPositionAdvancesOnlyWhenPlayingAndClamps() {
        let baseDate = Date(timeIntervalSince1970: 1_000)
        var state = mediaState(
            isPlaying: true,
            duration: 100,
            elapsedTime: 90,
            lastUpdated: baseDate
        )

        XCTAssertEqual(
            MediaPlaybackProgress.estimatedPosition(for: state, at: baseDate.addingTimeInterval(5)),
            95,
            accuracy: 0.001
        )
        XCTAssertEqual(
            MediaPlaybackProgress.estimatedPosition(for: state, at: baseDate.addingTimeInterval(20)),
            100,
            accuracy: 0.001
        )

        state.isPlaying = false
        XCTAssertEqual(
            MediaPlaybackProgress.estimatedPosition(for: state, at: baseDate.addingTimeInterval(20)),
            90,
            accuracy: 0.001
        )
    }

    func testLyricsSelectionUsesTimedLyricsAndPlainFallback() {
        let baseDate = Date(timeIntervalSince1970: 1_000)
        let timedState = mediaState(
            duration: 100,
            elapsedTime: 12,
            lastUpdated: baseDate,
            timedLyrics: [
                MediaTimedLyricLine(time: 0, text: "First"),
                MediaTimedLyricLine(time: 10, text: "Second"),
                MediaTimedLyricLine(time: 20, text: "Third")
            ]
        )

        XCTAssertEqual(
            MediaLyricsSelector.snapshot(for: timedState, at: baseDate.addingTimeInterval(12)),
            MediaLyricsSnapshot(current: "Second", next: "Third", after: "")
        )

        let plainState = mediaState(plainLyrics: "One\nTwo\nThree\nFour")
        XCTAssertEqual(
            MediaLyricsSelector.snapshot(for: plainState, at: baseDate),
            MediaLyricsSnapshot(current: "One", next: "Two", after: "Three")
        )

        let emptyState = mediaState(title: "Track", artist: "Artist")
        XCTAssertEqual(
            MediaLyricsSelector.snapshot(for: emptyState, at: baseDate),
            MediaLyricsSnapshot(current: "Lyrics unavailable", next: "Track", after: "Artist")
        )
    }

    func testParsesLRCIntoTimedLyrics() {
        XCTAssertEqual(
            MediaLyricsSelector.parseLRC("[00:01.50]Hello\n[00:03]World"),
            [
                MediaTimedLyricLine(time: 1.5, text: "Hello"),
                MediaTimedLyricLine(time: 3, text: "World")
            ]
        )
    }

    @MainActor
    func testCommandControllerSendsSystemCommandBeforeFallback() async {
        let systemSender = MockMediaSystemCommandSender(result: true)
        let fallback = MockMediaApplicationCommander(result: true)
        let controller = SystemFirstMediaCommandController(systemSender: systemSender, fallback: fallback)

        let didSend = await controller.togglePlayPause(for: mediaState(bundleIdentifier: "com.spotify.client"))

        XCTAssertTrue(didSend)
        XCTAssertEqual(systemSender.sentCommands, [.playPause])
        XCTAssertTrue(fallback.calls.isEmpty)
    }

    @MainActor
    func testCommandControllerFallsBackWhenSystemCommandFails() async {
        let systemSender = MockMediaSystemCommandSender(result: false)
        let fallback = MockMediaApplicationCommander(result: true)
        let controller = SystemFirstMediaCommandController(systemSender: systemSender, fallback: fallback)

        let didSend = await controller.next(for: mediaState(bundleIdentifier: "com.apple.Music"))

        XCTAssertTrue(didSend)
        XCTAssertEqual(systemSender.sentCommands, [.next])
        XCTAssertEqual(fallback.calls, ["next:com.apple.Music"])
    }

    @MainActor
    func testSeekClampsAndNoOpsWhenUnsupported() async {
        let provider = MockMediaPlaybackProvider(
            state: mediaState(duration: 100, elapsedTime: 10)
        )
        let unsupportedCommands = RecordingMediaCommands(canSeek: false)
        let unsupportedController = MediaController(
            provider: provider,
            commands: unsupportedCommands,
            initialState: mediaState(duration: 100, elapsedTime: 10)
        )

        unsupportedController.seek(to: 150)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(unsupportedCommands.seekCalls.isEmpty)

        let supportedCommands = RecordingMediaCommands(canSeek: true)
        let supportedController = MediaController(
            provider: provider,
            commands: supportedCommands,
            initialState: mediaState(duration: 100, elapsedTime: 10)
        )

        supportedController.seek(to: 150)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(supportedCommands.seekCalls, [100])
    }

    private func mediaState(
        bundleIdentifier: String? = "com.apple.Music",
        title: String = "Track",
        artist: String = "Artist",
        isPlaying: Bool = false,
        duration: TimeInterval = 0,
        elapsedTime: TimeInterval = 0,
        lastUpdated: Date = Date(timeIntervalSince1970: 1_000),
        album: String = "",
        artworkData: Data? = nil,
        plainLyrics: String = "",
        timedLyrics: [MediaTimedLyricLine] = []
    ) -> MediaPlaybackState {
        MediaPlaybackState(
            bundleIdentifier: bundleIdentifier,
            title: title,
            artist: artist,
            album: album,
            artworkData: artworkData,
            isPlaying: isPlaying,
            duration: duration,
            elapsedTime: elapsedTime,
            playbackRate: 1,
            lastUpdated: lastUpdated,
            plainLyrics: plainLyrics,
            timedLyrics: timedLyrics
        )
    }
}

private final class MockMediaSystemCommandSender: MediaSystemCommandSending {
    let result: Bool
    private(set) var sentCommands: [MediaPlaybackSystemCommand] = []

    init(result: Bool) {
        self.result = result
    }

    func send(_ command: MediaPlaybackSystemCommand) -> Bool {
        sentCommands.append(command)
        return result
    }
}

private final class MockMediaApplicationCommander: MediaApplicationCommanding {
    let result: Bool
    private(set) var calls: [String] = []

    init(result: Bool) {
        self.result = result
    }

    func togglePlayPause(bundleIdentifier: String?) async -> Bool {
        calls.append("toggle:\(bundleIdentifier ?? "nil")")
        return result
    }

    func previous(bundleIdentifier: String?) async -> Bool {
        calls.append("previous:\(bundleIdentifier ?? "nil")")
        return result
    }

    func next(bundleIdentifier: String?) async -> Bool {
        calls.append("next:\(bundleIdentifier ?? "nil")")
        return result
    }

    func seek(to seconds: TimeInterval, bundleIdentifier: String?) async -> Bool {
        calls.append("seek:\(Int(seconds)):\(bundleIdentifier ?? "nil")")
        return result
    }
}

@MainActor
private final class RecordingMediaCommands: MediaCommandControlling {
    let canSeek: Bool
    private(set) var seekCalls: [TimeInterval] = []

    init(canSeek: Bool) {
        self.canSeek = canSeek
    }

    func togglePlayPause(for state: MediaPlaybackState) async -> Bool { true }
    func previous(for state: MediaPlaybackState) async -> Bool { true }
    func next(for state: MediaPlaybackState) async -> Bool { true }

    func seek(to seconds: TimeInterval, for state: MediaPlaybackState) async -> Bool {
        seekCalls.append(seconds)
        return true
    }
}
