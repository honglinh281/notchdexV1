import AppKit
import XCTest

final class UsageAccumulatorTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private let selfBundle = "com.codex.ActivityTimeForNotch"

    func testAccumulatesForegroundAppTimeAcrossTicks() {
        var accumulator = UsageAccumulator(date: date(hour: 9))
        _ = accumulator.apply(sample: chrome(domain: nil), at: date(hour: 9), calendar: calendar, selfBundleIdentifier: selfBundle)
        let snapshot = accumulator.apply(sample: chrome(domain: nil), at: date(hour: 9, minute: 15), calendar: calendar, selfBundleIdentifier: selfBundle)

        XCTAssertEqual(snapshot.totalUsage, 15 * 60, accuracy: 0.1)
        XCTAssertEqual(snapshot.appItems.first?.displayName, "Chrome")
        XCTAssertEqual(snapshot.appItems.first?.duration ?? 0, 15 * 60, accuracy: 0.1)
        XCTAssertEqual(snapshot.activeApplication?.displayName, "Chrome")
        XCTAssertEqual(snapshot.activeApplicationDuration ?? 0, 15 * 60, accuracy: 0.1)
    }

    func testActiveApplicationDurationDoesNotDependOnTopAppRows() {
        var accumulator = UsageAccumulator(date: date(hour: 9))
        var currentDate = date(hour: 9)

        for index in 1...5 {
            let sample = appSample(identifier: "com.example.App\(index)", displayName: "App \(index)")
            _ = accumulator.apply(sample: sample, at: currentDate, calendar: calendar, selfBundleIdentifier: selfBundle)
            currentDate = currentDate.addingTimeInterval(TimeInterval((70 - (index * 10)) * 60))
            _ = accumulator.apply(sample: sample, at: currentDate, calendar: calendar, selfBundleIdentifier: selfBundle)
        }

        let activeSample = appSample(identifier: "com.example.Active", displayName: "Active")
        _ = accumulator.apply(sample: activeSample, at: currentDate, calendar: calendar, selfBundleIdentifier: selfBundle)
        let snapshot = accumulator.apply(
            sample: activeSample,
            at: currentDate.addingTimeInterval(60),
            calendar: calendar,
            selfBundleIdentifier: selfBundle
        )

        XCTAssertEqual(snapshot.activeApplication?.displayName, "Active")
        XCTAssertEqual(snapshot.activeApplicationDuration ?? 0, 60, accuracy: 0.1)
        XCTAssertFalse(snapshot.appItems.contains { $0.bundleIdentifier == "com.example.Active" })
    }

    func testAppSwitchFinalizesLongestStretch() {
        var accumulator = UsageAccumulator(date: date(hour: 9))
        _ = accumulator.apply(sample: chrome(domain: nil), at: date(hour: 9), calendar: calendar, selfBundleIdentifier: selfBundle)
        _ = accumulator.apply(sample: chrome(domain: nil), at: date(hour: 9, minute: 10), calendar: calendar, selfBundleIdentifier: selfBundle)
        let snapshot = accumulator.apply(sample: figma, at: date(hour: 9, minute: 10, second: 30), calendar: calendar, selfBundleIdentifier: selfBundle)

        XCTAssertEqual(snapshot.longestStretch, (10 * 60) + 30, accuracy: 0.1)
        XCTAssertEqual(snapshot.totalUsage, (10 * 60) + 30, accuracy: 0.1)
    }

    func testExcludesSelfApp() {
        var accumulator = UsageAccumulator(date: date(hour: 9))
        let selfSample = ActiveApplicationSample(
            bundleIdentifier: selfBundle,
            displayName: "Activity Time",
            applicationURL: nil,
            websiteDomain: nil
        )

        _ = accumulator.apply(sample: selfSample, at: date(hour: 9), calendar: calendar, selfBundleIdentifier: selfBundle)
        let snapshot = accumulator.apply(sample: selfSample, at: date(hour: 10), calendar: calendar, selfBundleIdentifier: selfBundle)

        XCTAssertEqual(snapshot.totalUsage, 0, accuracy: 0.1)
        XCTAssertTrue(snapshot.appItems.isEmpty)
        XCTAssertNil(snapshot.activeApplication)
    }

    func testDailyRolloverCompletesPreviousRecordAndTracksNewDay() {
        var accumulator = UsageAccumulator(date: date(day: 22, hour: 23, minute: 50))
        _ = accumulator.apply(sample: chrome(domain: nil), at: date(day: 22, hour: 23, minute: 50), calendar: calendar, selfBundleIdentifier: selfBundle)
        let update = accumulator.applyWithRollover(sample: chrome(domain: nil), at: date(day: 23, hour: 0, minute: 5), calendar: calendar, selfBundleIdentifier: selfBundle)

        XCTAssertEqual(update.completedRecord?.dateKey, "2026-04-22")
        XCTAssertEqual(update.completedRecord?.apps.first?.duration ?? 0, 10 * 60, accuracy: 0.1)
        XCTAssertEqual(update.snapshot.dateKey, "2026-04-23")
        XCTAssertEqual(update.snapshot.totalUsage, 5 * 60, accuracy: 0.1)
    }

    func testPersistenceRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = FileUsageStore(rootDirectory: directory)
        let record = UsageDayRecord(
            dateKey: "2026-04-22",
            apps: [UsageEntry(identifier: "com.google.Chrome", displayName: "Chrome", duration: 120)],
            websites: [UsageEntry(identifier: "youtube.com", displayName: "youtube.com", duration: 90)],
            longestStretch: 120
        )

        try store.save(record)
        XCTAssertEqual(try store.load(for: "2026-04-22"), record)
        try store.reset(dateKey: "2026-04-22")
        XCTAssertNil(try store.load(for: "2026-04-22"))
    }

    func testFileStorePrunesRecordsOutsideCurrentMonth() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = FileUsageStore(rootDirectory: directory)

        try store.save(record(dateKey: "2026-03-31", duration: 60))
        try store.save(record(dateKey: "2026-04-01", duration: 120))
        try store.save(record(dateKey: "2026-04-22", duration: 180))
        try store.save(record(dateKey: "2026-05-01", duration: 240))

        try store.pruneRecords(keepingMonthOf: date(day: 22, hour: 12), calendar: calendar)

        XCTAssertEqual(try store.availableDateKeys(), ["2026-04-01", "2026-04-22"])
    }

    func testDateNavigationBoundsCurrentMonthAndToday() {
        let firstDay = ActivityDateNavigation(
            selectedDate: date(day: 1, hour: 12),
            currentDate: date(day: 22, hour: 12),
            calendar: calendar
        )
        XCTAssertFalse(firstDay.canSelectPreviousDay)
        XCTAssertTrue(firstDay.canSelectNextDay)
        XCTAssertFalse(firstDay.isToday)

        let today = ActivityDateNavigation(
            selectedDate: date(day: 22, hour: 8),
            currentDate: date(day: 22, hour: 12),
            calendar: calendar
        )
        XCTAssertTrue(today.canSelectPreviousDay)
        XCTAssertFalse(today.canSelectNextDay)
        XCTAssertTrue(today.isToday)

        let currentFirstDay = ActivityDateNavigation(
            selectedDate: date(day: 1, hour: 8),
            currentDate: date(day: 1, hour: 12),
            calendar: calendar
        )
        XCTAssertFalse(currentFirstDay.canSelectPreviousDay)
        XCTAssertFalse(currentFirstDay.canSelectNextDay)
        XCTAssertTrue(currentFirstDay.isToday)
    }

    func testHistorySnapshotLoadsPersistedRecordAndMissingDayIsEmpty() throws {
        let storedRecord = record(dateKey: "2026-04-21", duration: 120)
        let snapshot = UsageSnapshot.history(
            for: date(day: 21, hour: 8),
            currentDate: date(day: 22, hour: 12),
            calendar: calendar,
            record: storedRecord
        )

        XCTAssertEqual(snapshot.dateKey, "2026-04-21")
        XCTAssertEqual(snapshot.totalUsage, 120, accuracy: 0.1)
        XCTAssertEqual(snapshot.appItems.first?.displayName, "Chrome")
        XCTAssertEqual(snapshot.elapsedToday, 24 * 60 * 60, accuracy: 0.1)
        XCTAssertNil(snapshot.activeApplication)
        XCTAssertNil(snapshot.activeApplicationDuration)

        let missing = UsageSnapshot.history(
            for: date(day: 20, hour: 8),
            currentDate: date(day: 22, hour: 12),
            calendar: calendar,
            record: nil
        )
        XCTAssertEqual(missing.dateKey, "2026-04-20")
        XCTAssertEqual(missing.totalUsage, 0, accuracy: 0.1)
        XCTAssertTrue(missing.appItems.isEmpty)
        XCTAssertNil(missing.activeApplicationDuration)
    }

    @MainActor
    func testActivityViewModelHistoricalSelectionKeepsTodaySnapshotLive() throws {
        let store = MemoryUsageStore(record: record(dateKey: "2026-04-21", duration: 120))
        try store.save(record(dateKey: "2026-04-22", duration: 240))
        let sampler = ActiveApplicationSampler(
            provider: EmptyForegroundApplicationProvider(),
            browserResolver: NullBrowserActivityResolver(),
            selfBundleIdentifier: selfBundle
        )
        let tracker = ForegroundAppTracker(
            sampler: sampler,
            store: store,
            calendar: calendar,
            now: date(day: 22, hour: 12)
        )
        let viewModel = ActivityViewModel(
            tracker: tracker,
            pomodoro: PomodoroController(store: MemoryPomodoroStore(), notifier: NullPomodoroNotifier(), now: date(day: 22, hour: 12))
        )

        viewModel.selectPreviousDay(at: date(day: 22, hour: 12))
        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-21")
        XCTAssertEqual(viewModel.snapshot.totalUsage, 120, accuracy: 0.1)

        tracker.refresh(at: date(day: 22, hour: 12, minute: 5))
        XCTAssertEqual(tracker.snapshot.dateKey, "2026-04-22")
        XCTAssertEqual(viewModel.liveSnapshot.dateKey, "2026-04-22")
        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-21")

        viewModel.selectNextDay(at: date(day: 22, hour: 12, minute: 5))
        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-22")
    }

    func testOverlayPresentationStateMetrics() {
        XCTAssertEqual(OverlayPresentationState.compact.surfaceSize, CGSize(width: 290, height: 34))
        XCTAssertEqual(OverlayPresentationState.expanded.surfaceSize, CGSize(width: 364, height: 482))
        XCTAssertEqual(OverlayPresentationState.compact.cornerRadius, 8)
        XCTAssertEqual(OverlayPresentationState.expanded.cornerRadius, 24)
    }

    func testNotchShoulderedSurfaceGeometryKeepsTopFullWidthAndNarrowsBody() {
        let geometry = NotchShoulderedSurfaceGeometry(
            bottomRadius: 8,
            sideShoulderDepth: 4,
            sideShoulderHeight: 8
        )
        .resolved(in: CGRect(x: 0, y: 0, width: 290, height: 34))

        XCTAssertEqual(geometry.topLeft.x, 0, accuracy: 0.001)
        XCTAssertEqual(geometry.topLeft.y, 0, accuracy: 0.001)
        XCTAssertEqual(geometry.topRight.x, 290, accuracy: 0.001)
        XCTAssertEqual(geometry.topRight.y, 0, accuracy: 0.001)
        XCTAssertEqual(geometry.leftBodyX, 4, accuracy: 0.001)
        XCTAssertEqual(geometry.rightBodyX, 286, accuracy: 0.001)
        XCTAssertEqual(geometry.shoulderEndY, 8, accuracy: 0.001)
        XCTAssertEqual(geometry.leftShoulderEnd.x, 4, accuracy: 0.001)
        XCTAssertEqual(geometry.leftShoulderEnd.y, 8, accuracy: 0.001)
        XCTAssertEqual(geometry.rightShoulderEnd.x, 286, accuracy: 0.001)
        XCTAssertEqual(geometry.rightShoulderEnd.y, 8, accuracy: 0.001)
    }

    func testNotchShoulderedSurfaceGeometryPreservesBottomRadiusAndScalesShoulder() {
        let geometry = NotchShoulderedSurfaceGeometry(
            bottomRadius: 16,
            sideShoulderDepth: 8,
            sideShoulderHeight: 16
        )
        .resolved(in: CGRect(x: 0, y: 0, width: 580, height: 68))

        XCTAssertEqual(geometry.leftBodyX, 8, accuracy: 0.001)
        XCTAssertEqual(geometry.rightBodyX, 572, accuracy: 0.001)
        XCTAssertEqual(geometry.shoulderEndY, 16, accuracy: 0.001)
        XCTAssertEqual(geometry.bottomRadius, 16, accuracy: 0.001)
        XCTAssertEqual(geometry.rightBottomEdgeStart.x, 572, accuracy: 0.001)
        XCTAssertEqual(geometry.rightBottomEdgeStart.y, 52, accuracy: 0.001)
        XCTAssertEqual(geometry.rightBottomArcEnd.x, 556, accuracy: 0.001)
        XCTAssertEqual(geometry.rightBottomArcEnd.y, 68, accuracy: 0.001)
        XCTAssertEqual(geometry.leftBottomArcStart.x, 24, accuracy: 0.001)
        XCTAssertEqual(geometry.leftBottomArcStart.y, 68, accuracy: 0.001)
        XCTAssertEqual(geometry.leftBottomEdgeEnd.x, 8, accuracy: 0.001)
        XCTAssertEqual(geometry.leftBottomEdgeEnd.y, 52, accuracy: 0.001)
    }

    func testOverlayMetricsResolverKeepsBaselineAtDefaultResolution() {
        let auxiliaryWidth = (1512.0 - 185.0) / 2.0
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 32,
            auxiliaryTopLeftWidth: auxiliaryWidth,
            auxiliaryTopRightWidth: auxiliaryWidth,
            hasNotch: true
        )

        XCTAssertEqual(metrics.scale, 1, accuracy: 0.001)
        XCTAssertEqual(metrics.hardwareNotchSize.width, 185, accuracy: 0.001)
        XCTAssertEqual(metrics.hardwareNotchSize.height, 32, accuracy: 0.001)
        XCTAssertEqual(metrics.compactSize.width, 290, accuracy: 0.001)
        XCTAssertEqual(metrics.compactSize.height, 34, accuracy: 0.001)
        XCTAssertEqual(metrics.expandedSize.width, 364, accuracy: 0.001)
        XCTAssertEqual(metrics.expandedSize.height, 482, accuracy: 0.001)
    }

    func testOverlayMetricsResolverFallsBackToScreenHeightWhenSafeAreaLooksFixed() {
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            safeAreaTop: 32,
            hasNotch: true
        )
        let expectedScale = 1169.0 / 982.0

        XCTAssertEqual(metrics.scale, expectedScale, accuracy: 0.001)
        XCTAssertEqual(metrics.compactSize.width, 290 * expectedScale, accuracy: 0.01)
        XCTAssertEqual(metrics.compactSize.height, 34 * expectedScale, accuracy: 0.01)
    }

    func testOverlayMetricsResolverUsesMeasuredHardwareNotchAtScaledResolution() {
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            safeAreaTop: 38,
            auxiliaryTopLeftWidth: 790,
            auxiliaryTopRightWidth: 790,
            hasNotch: true
        )
        let expectedScale = max(220.0 / 185.0, 38.0 / 32.0)

        XCTAssertEqual(metrics.scale, expectedScale, accuracy: 0.001)
        XCTAssertEqual(metrics.hardwareNotchSize.width, 220, accuracy: 0.001)
        XCTAssertEqual(metrics.hardwareNotchSize.height, 38, accuracy: 0.001)
        XCTAssertEqual(metrics.compactSize.width, 290 * expectedScale, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(metrics.compactSize.height, 38 + (2 * expectedScale))
    }

    func testOverlayMetricsResolverSupportsNative3024ResolutionScale() {
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 3024, height: 1964),
            safeAreaTop: 64,
            auxiliaryTopLeftWidth: 1327,
            auxiliaryTopRightWidth: 1327,
            hasNotch: true
        )

        XCTAssertEqual(metrics.scale, 2, accuracy: 0.001)
        XCTAssertGreaterThan(metrics.scale, 1.30)
        XCTAssertEqual(metrics.hardwareNotchSize.width, 370, accuracy: 0.001)
        XCTAssertEqual(metrics.hardwareNotchSize.height, 64, accuracy: 0.001)
        XCTAssertEqual(metrics.compactSize.width, 580, accuracy: 0.001)
        XCTAssertEqual(metrics.compactSize.height, 68, accuracy: 0.001)
        XCTAssertEqual(metrics.expandedSize.width, 728, accuracy: 0.001)
        XCTAssertEqual(metrics.expandedSize.height, 964, accuracy: 0.001)
    }

    func testOverlayMetricsResolverUsesSafeAreaWhenItChangesWithNotch() {
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 38,
            hasNotch: true
        )
        let expectedScale = 38.0 / 32.0

        XCTAssertEqual(metrics.scale, expectedScale, accuracy: 0.001)
        XCTAssertEqual(metrics.compactCornerRadius, 8 * expectedScale, accuracy: 0.001)
    }

    func testOverlayMetricsResolverKeepsBaseScaleForNonNotchScreens() {
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            safeAreaTop: 0,
            hasNotch: false
        )

        XCTAssertEqual(metrics.scale, 1, accuracy: 0.001)
        XCTAssertEqual(metrics.canvasSize, CGSize(width: 364, height: 482))
    }

    func testOverlayMetricsResolverClampsExtremeScales() {
        let small = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 500, height: 500),
            safeAreaTop: 0,
            hasNotch: true
        )
        let large = OverlayDisplayMetricsResolver.resolve(
            screenFrame: CGRect(x: 0, y: 0, width: 5000, height: 5000),
            safeAreaTop: 0,
            hasNotch: true
        )

        XCTAssertEqual(small.scale, OverlayDisplayMetricsResolver.minimumScale, accuracy: 0.001)
        XCTAssertEqual(large.scale, OverlayDisplayMetricsResolver.maximumScale, accuracy: 0.001)
    }

    func testOverlayWindowFrameResolverAnchorsBaselineNotchToScreenTop() {
        let screenFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let frame = OverlayWindowFrameResolver.resolve(
            screenFrame: screenFrame,
            canvasSize: CompactOverlayMetrics.canvasSize,
            isNotchScreen: true
        )

        XCTAssertEqual(frame.maxY, screenFrame.maxY + OverlayWindowFrameResolver.topOverscan, accuracy: 0.001)
        XCTAssertEqual(frame.midX, screenFrame.midX, accuracy: 0.001)
        XCTAssertEqual(frame.height, CompactOverlayMetrics.canvasSize.height, accuracy: 0.001)
    }

    func testOverlayWindowFrameResolverAnchorsScaledNotchToScreenTop() {
        let screenFrame = CGRect(x: 0, y: 0, width: 1800, height: 1169)
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: screenFrame,
            safeAreaTop: 38,
            auxiliaryTopLeftWidth: 790,
            auxiliaryTopRightWidth: 790,
            hasNotch: true
        )
        let frame = OverlayWindowFrameResolver.resolve(
            screenFrame: screenFrame,
            canvasSize: metrics.canvasSize,
            isNotchScreen: true
        )

        XCTAssertEqual(frame.maxY, screenFrame.maxY + OverlayWindowFrameResolver.topOverscan, accuracy: 0.001)
        XCTAssertEqual(frame.midX, screenFrame.midX, accuracy: 0.001)
        XCTAssertEqual(frame.size.width, metrics.canvasSize.width, accuracy: 0.001)
        XCTAssertEqual(frame.size.height, metrics.canvasSize.height, accuracy: 0.001)
    }

    func testOverlayWindowFrameResolverAnchorsNativeResolutionNotchToScreenTop() {
        let screenFrame = CGRect(x: 0, y: 0, width: 3024, height: 1964)
        let metrics = OverlayDisplayMetricsResolver.resolve(
            screenFrame: screenFrame,
            safeAreaTop: 64,
            auxiliaryTopLeftWidth: 1327,
            auxiliaryTopRightWidth: 1327,
            hasNotch: true
        )
        let frame = OverlayWindowFrameResolver.resolve(
            screenFrame: screenFrame,
            canvasSize: metrics.canvasSize,
            isNotchScreen: true
        )

        XCTAssertEqual(frame.maxY, screenFrame.maxY + OverlayWindowFrameResolver.topOverscan, accuracy: 0.001)
        XCTAssertEqual(frame.midX, screenFrame.midX, accuracy: 0.001)
        XCTAssertEqual(frame.size.width, metrics.canvasSize.width, accuracy: 0.001)
        XCTAssertEqual(frame.size.height, metrics.canvasSize.height, accuracy: 0.001)
    }

    func testOverlayWindowFrameResolverKeepsTopAnchorWithNonZeroScreenOrigin() {
        let screenFrame = CGRect(x: -300, y: 200, width: 1512, height: 982)
        let frame = OverlayWindowFrameResolver.resolve(
            screenFrame: screenFrame,
            canvasSize: CompactOverlayMetrics.canvasSize,
            isNotchScreen: true
        )

        XCTAssertEqual(frame.maxY, screenFrame.maxY + OverlayWindowFrameResolver.topOverscan, accuracy: 0.001)
        XCTAssertEqual(frame.midX, screenFrame.midX, accuracy: 0.001)
    }

    func testOverlayWindowFrameResolverAnchorsNonNotchScreensToTop() {
        let screenFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = OverlayWindowFrameResolver.resolve(
            screenFrame: screenFrame,
            canvasSize: CompactOverlayMetrics.canvasSize,
            isNotchScreen: false
        )

        XCTAssertEqual(frame.maxY, screenFrame.maxY + OverlayWindowFrameResolver.topOverscan, accuracy: 0.001)
        XCTAssertEqual(frame.midX, screenFrame.midX, accuracy: 0.001)
    }

    func testOverlayWindowFrameResolverAnchorsNonNotchScreenWithNonZeroOriginToTop() {
        let screenFrame = CGRect(x: 1512, y: -200, width: 1920, height: 1080)
        let frame = OverlayWindowFrameResolver.resolve(
            screenFrame: screenFrame,
            canvasSize: CompactOverlayMetrics.canvasSize,
            isNotchScreen: false
        )

        XCTAssertEqual(frame.maxY, screenFrame.maxY + OverlayWindowFrameResolver.topOverscan, accuracy: 0.001)
        XCTAssertEqual(frame.midX, screenFrame.midX, accuracy: 0.001)
    }

    func testOverlayScreenResolverPrefersMainDisplayIDOverFallbackIndex() {
        let fallbackDisplayID: CGDirectDisplayID = 101
        let mainDisplayID: CGDirectDisplayID = 202

        let index = OverlayScreenResolver.preferredScreenIndex(
            displayIDs: [fallbackDisplayID, mainDisplayID],
            mainDisplayID: mainDisplayID,
            fallbackIndex: 0
        )

        XCTAssertEqual(index, 1)
    }

    func testOverlayWindowLevelPolicyStaysAboveMainMenu() {
        XCTAssertGreaterThan(
            OverlayWindowLevelPolicy.overlayLevel.rawValue,
            OverlayWindowLevelPolicy.mainMenuLevel.rawValue
        )
    }

    @MainActor
    func testOverlayPanelUsesOverlayWindowLevelPolicy() {
        let panel = OverlayPanel(contentRect: CGRect(origin: .zero, size: CGSize(width: 10, height: 10)))

        XCTAssertEqual(panel.level, OverlayWindowLevelPolicy.overlayLevel)
    }

    @MainActor
    func testOverlayPanelDoesNotConstrainRequestedFrame() {
        let panel = OverlayPanel(contentRect: CGRect(origin: .zero, size: CGSize(width: 10, height: 10)))
        let requestedFrame = CGRect(x: 120, y: 340, width: 364, height: 482)

        XCTAssertEqual(panel.constrainFrameRect(requestedFrame, to: nil), requestedFrame)
    }

    @MainActor
    func testOverlayHoverExpansionDelayAndCancellation() async throws {
        let controller = OverlayPresentationController(expandDelay: 0.05, collapseDelay: 0.05)

        controller.handleHoverEntered()
        XCTAssertEqual(controller.state, .compact)
        try await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertEqual(controller.state, .compact)

        controller.handleHoverExited()
        try await Task.sleep(nanoseconds: 70_000_000)
        XCTAssertEqual(controller.state, .compact)

        controller.handleHoverEntered()
        try await Task.sleep(nanoseconds: 70_000_000)
        XCTAssertEqual(controller.state, .expanded)

        controller.handleHoverExited()
        try await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertEqual(controller.state, .expanded)
        try await Task.sleep(nanoseconds: 70_000_000)
        XCTAssertEqual(controller.state, .compact)
    }

    @MainActor
    func testOverlayAutoCollapseLockKeepsExpandedState() async throws {
        let controller = OverlayPresentationController(expandDelay: 0.01, collapseDelay: 0.03)

        controller.expandImmediately()
        controller.lockAutoCollapse()
        controller.handleHoverExited()
        try await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(controller.state, .expanded)

        controller.unlockAutoCollapse()
        controller.handleHoverExited()
        try await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(controller.state, .compact)
    }

    func testActivityCompactTimeFormatter() {
        XCTAssertEqual(ActivityCompactTimeFormatter.usage(0), "0m")
        XCTAssertEqual(ActivityCompactTimeFormatter.usage(23 * 60), "23m")
        XCTAssertEqual(ActivityCompactTimeFormatter.usage((1 * 3600) + (5 * 60)), "1h05m")
        XCTAssertEqual(ActivityCompactTimeFormatter.usage((12 * 3600) + (37 * 60)), "12h37m")
    }

    func testCompactNotchMotionOffsetsConvergeTowardCenter() {
        let offsets = CompactNotchMotionMetrics.offsets(
            progress: 1,
            width: 290,
            padding: 8,
            iconWidth: 20,
            textWidth: 60,
            reduceMotion: false
        )
        let centerX: CGFloat = 145

        XCTAssertGreaterThan(offsets.leadingX, 0)
        XCTAssertLessThan(offsets.trailingX, 0)
        XCTAssertEqual(8 + 10 + offsets.leadingX, centerX, accuracy: 0.001)
        XCTAssertEqual(290 - 8 - 30 + offsets.trailingX, centerX, accuracy: 0.001)
    }

    func testCompactNotchMotionOffsetsRespectReduceMotion() {
        let offsets = CompactNotchMotionMetrics.offsets(
            progress: 1,
            width: 290,
            padding: 8,
            iconWidth: 20,
            textWidth: 60,
            reduceMotion: true
        )

        XCTAssertEqual(offsets, CompactNotchMotionOffsets(leadingX: 0, trailingX: 0))
    }

    @MainActor
    func testActivityViewModelDateButtonsStopAtFirstOfMonthAndToday() throws {
        let store = MemoryUsageStore()
        try store.save(record(dateKey: "2026-04-01", duration: 60))
        try store.save(record(dateKey: "2026-04-02", duration: 120))
        try store.save(record(dateKey: "2026-04-03", duration: 180))
        let sampler = ActiveApplicationSampler(
            provider: EmptyForegroundApplicationProvider(),
            browserResolver: NullBrowserActivityResolver(),
            selfBundleIdentifier: selfBundle
        )
        let tracker = ForegroundAppTracker(
            sampler: sampler,
            store: store,
            calendar: calendar,
            now: date(day: 3, hour: 12)
        )
        let viewModel = ActivityViewModel(
            tracker: tracker,
            pomodoro: PomodoroController(store: MemoryPomodoroStore(), notifier: NullPomodoroNotifier(), now: date(day: 3, hour: 12))
        )

        viewModel.selectPreviousDay(at: date(day: 3, hour: 12))
        viewModel.selectPreviousDay(at: date(day: 3, hour: 12))
        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-01")
        XCTAssertFalse(viewModel.dateNavigation.canSelectPreviousDay)

        viewModel.selectPreviousDay(at: date(day: 3, hour: 12))
        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-01")

        viewModel.selectNextDay(at: date(day: 3, hour: 12))
        viewModel.selectNextDay(at: date(day: 3, hour: 12))
        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-03")
        XCTAssertFalse(viewModel.dateNavigation.canSelectNextDay)

        viewModel.selectNextDay(at: date(day: 3, hour: 12))
        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-03")
    }

    @MainActor
    func testActivityViewModelDisablesBothDateButtonsWhenTodayIsFirstOfMonth() {
        let store = MemoryUsageStore(record: record(dateKey: "2026-04-01", duration: 60))
        let sampler = ActiveApplicationSampler(
            provider: EmptyForegroundApplicationProvider(),
            browserResolver: NullBrowserActivityResolver(),
            selfBundleIdentifier: selfBundle
        )
        let tracker = ForegroundAppTracker(
            sampler: sampler,
            store: store,
            calendar: calendar,
            now: date(day: 1, hour: 12)
        )
        let viewModel = ActivityViewModel(
            tracker: tracker,
            pomodoro: PomodoroController(store: MemoryPomodoroStore(), notifier: NullPomodoroNotifier(), now: date(day: 1, hour: 12))
        )

        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-01")
        XCTAssertFalse(viewModel.dateNavigation.canSelectPreviousDay)
        XCTAssertFalse(viewModel.dateNavigation.canSelectNextDay)

        viewModel.selectPreviousDay(at: date(day: 1, hour: 12))
        viewModel.selectNextDay(at: date(day: 1, hour: 12))

        XCTAssertEqual(viewModel.snapshot.dateKey, "2026-04-01")
        XCTAssertFalse(viewModel.dateNavigation.canSelectPreviousDay)
        XCTAssertFalse(viewModel.dateNavigation.canSelectNextDay)
    }

    func testWebsiteDomainRowsAndBrowserFallback() {
        var accumulator = UsageAccumulator(date: date(hour: 9))
        _ = accumulator.apply(sample: chrome(domain: "youtube.com"), at: date(hour: 9), calendar: calendar, selfBundleIdentifier: selfBundle)
        let withDomain = accumulator.apply(sample: chrome(domain: "youtube.com"), at: date(hour: 9, minute: 2), calendar: calendar, selfBundleIdentifier: selfBundle)

        XCTAssertEqual(withDomain.websiteItems.first?.displayName, "youtube.com")
        XCTAssertEqual(withDomain.websiteItems.first?.duration ?? 0, 120, accuracy: 0.1)

        var fallbackAccumulator = UsageAccumulator(date: date(hour: 10))
        _ = fallbackAccumulator.apply(sample: chrome(domain: nil), at: date(hour: 10), calendar: calendar, selfBundleIdentifier: selfBundle)
        let fallback = fallbackAccumulator.apply(sample: chrome(domain: nil), at: date(hour: 10, minute: 3), calendar: calendar, selfBundleIdentifier: selfBundle)

        XCTAssertEqual(fallback.websiteItems.first?.displayName, "Chrome")
        XCTAssertEqual(fallback.websiteItems.first?.duration ?? 0, 180, accuracy: 0.1)
    }

    private var figma: ActiveApplicationSample {
        ActiveApplicationSample(
            bundleIdentifier: "com.figma.Desktop",
            displayName: "Figma",
            applicationURL: nil,
            websiteDomain: nil
        )
    }

    private func chrome(domain: String?) -> ActiveApplicationSample {
        ActiveApplicationSample(
            bundleIdentifier: "com.google.Chrome",
            displayName: "Chrome",
            applicationURL: nil,
            websiteDomain: domain
        )
    }

    private func appSample(identifier: String, displayName: String) -> ActiveApplicationSample {
        ActiveApplicationSample(
            bundleIdentifier: identifier,
            displayName: displayName,
            applicationURL: nil,
            websiteDomain: nil
        )
    }

    private func record(dateKey: String, duration: TimeInterval) -> UsageDayRecord {
        UsageDayRecord(
            dateKey: dateKey,
            apps: [UsageEntry(identifier: "com.google.Chrome", displayName: "Chrome", duration: duration)],
            websites: [],
            longestStretch: duration
        )
    }

    private func date(day: Int = 22, hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        Date.make(
            year: 2026,
            month: 4,
            day: day,
            hour: hour,
            minute: minute,
            second: second,
            calendar: calendar
        )
    }
}

private struct EmptyForegroundApplicationProvider: ForegroundApplicationProviding {
    func frontmostApplication() -> NSRunningApplication? {
        nil
    }
}
