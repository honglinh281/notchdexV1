import AppKit
import Combine
import Foundation

struct UsageAccumulatorUpdate: Equatable {
    var snapshot: UsageSnapshot
    var completedRecord: UsageDayRecord?
}

struct UsageAccumulator: Equatable {
    private(set) var dateKey: String
    private(set) var appDurations: [String: AppUsageRecord]
    private(set) var websiteDurations: [String: WebsiteUsageRecord]
    private(set) var longestStretch: TimeInterval
    private var activeSample: ActiveApplicationSample?
    private var currentAppSessionStart: Date?
    private var lastSampleDate: Date?

    init(
        date: Date = Date(),
        calendar: Calendar = .current,
        record: UsageDayRecord? = nil
    ) {
        self.dateKey = DateKeyFormatter.string(from: date, calendar: calendar)
        self.appDurations = Dictionary(
            uniqueKeysWithValues: (record?.apps ?? []).map {
                ($0.identifier, AppUsageRecord(bundleIdentifier: $0.identifier, displayName: $0.displayName, duration: $0.duration))
            }
        )
        self.websiteDurations = Dictionary(
            uniqueKeysWithValues: (record?.websites ?? []).map {
                ($0.identifier, WebsiteUsageRecord(domain: $0.identifier, duration: $0.duration))
            }
        )
        self.longestStretch = record?.longestStretch ?? 0
    }

    mutating func apply(
        sample rawSample: ActiveApplicationSample?,
        at date: Date,
        calendar: Calendar = .current,
        selfBundleIdentifier: String
    ) -> UsageSnapshot {
        applyWithRollover(
            sample: rawSample,
            at: date,
            calendar: calendar,
            selfBundleIdentifier: selfBundleIdentifier
        ).snapshot
    }

    mutating func applyWithRollover(
        sample rawSample: ActiveApplicationSample?,
        at date: Date,
        calendar: Calendar = .current,
        selfBundleIdentifier: String
    ) -> UsageAccumulatorUpdate {
        let nextDateKey = DateKeyFormatter.string(from: date, calendar: calendar)
        let sample = normalizedSample(rawSample, selfBundleIdentifier: selfBundleIdentifier)

        if nextDateKey != dateKey {
            let previousDayBoundary = nextDayBoundary(after: dateKey, fallbackDate: date, calendar: calendar)
            accrueCurrentSample(until: previousDayBoundary)
            finalizeCurrentSession(until: previousDayBoundary)
            let completedRecord = record()

            reset(for: date, calendar: calendar)
            let newDayStart = calendar.startOfDay(for: date)
            updateSession(with: sample, at: newDayStart)
            lastSampleDate = newDayStart
            accrueCurrentSample(until: date)
            updateSession(with: sample, at: date)
            lastSampleDate = date

            return UsageAccumulatorUpdate(
                snapshot: snapshot(at: date, calendar: calendar),
                completedRecord: completedRecord
            )
        }

        accrueCurrentSample(until: date)
        updateSession(with: sample, at: date)
        lastSampleDate = date

        return UsageAccumulatorUpdate(
            snapshot: snapshot(at: date, calendar: calendar),
            completedRecord: nil
        )
    }

    mutating func reset(for date: Date = Date(), calendar: Calendar = .current) {
        dateKey = DateKeyFormatter.string(from: date, calendar: calendar)
        appDurations = [:]
        websiteDurations = [:]
        longestStretch = 0
        activeSample = nil
        currentAppSessionStart = nil
        lastSampleDate = nil
    }

    func record() -> UsageDayRecord {
        UsageDayRecord(
            dateKey: dateKey,
            apps: appDurations.values
                .map { UsageEntry(identifier: $0.bundleIdentifier, displayName: $0.displayName, duration: $0.duration) }
                .sorted { $0.identifier < $1.identifier },
            websites: websiteDurations.values
                .map { UsageEntry(identifier: $0.domain, displayName: $0.domain, duration: $0.duration) }
                .sorted { $0.identifier < $1.identifier },
            longestStretch: longestStretch
        )
    }

    func snapshot(at date: Date, calendar: Calendar = .current) -> UsageSnapshot {
        let appItems = appDurations.values
            .filter { $0.duration > 0 }
            .sorted {
                if $0.duration == $1.duration {
                    return $0.displayName < $1.displayName
                }
                return $0.duration > $1.duration
            }
            .prefix(5)
            .map {
                ActivityUsageItem(
                    bundleIdentifier: $0.bundleIdentifier,
                    displayName: $0.displayName,
                    duration: $0.duration
                )
            }

        let domainItems = websiteDurations.values
            .filter { $0.duration > 0 }
            .sorted {
                if $0.duration == $1.duration {
                    return $0.domain < $1.domain
                }
                return $0.duration > $1.duration
            }
            .prefix(4)
            .map {
                WebsiteUsageItem(
                    id: $0.domain,
                    displayName: $0.domain,
                    duration: $0.duration,
                    icon: .domain($0.domain)
                )
            }

        let websites = domainItems.isEmpty ? browserFallbackItems().prefix(4).map { $0 } : domainItems.map { $0 }
        let liveLongestStretch = currentAppSessionStart.map { max(longestStretch, date.timeIntervalSince($0)) } ?? longestStretch
        let totalUsage = appDurations.values.reduce(0) { $0 + $1.duration }
        let activeApplicationDuration = activeSample.map {
            appDurations[$0.bundleIdentifier]?.duration ?? 0
        }

        return UsageSnapshot(
            dateKey: dateKey,
            capturedAt: date,
            totalUsage: totalUsage,
            elapsedToday: ActivityMetrics.elapsedToday(at: date, calendar: calendar),
            longestStretch: liveLongestStretch,
            activeApplication: activeSample,
            activeApplicationDuration: activeApplicationDuration,
            appItems: Array(appItems),
            websiteItems: Array(websites)
        )
    }

    private mutating func accrueCurrentSample(until date: Date) {
        guard let activeSample, let lastSampleDate else {
            return
        }

        let delta = max(0, date.timeIntervalSince(lastSampleDate))
        guard delta > 0 else {
            return
        }

        var appRecord = appDurations[activeSample.bundleIdentifier] ?? AppUsageRecord(
            bundleIdentifier: activeSample.bundleIdentifier,
            displayName: activeSample.displayName,
            duration: 0
        )
        appRecord.displayName = activeSample.displayName
        appRecord.duration += delta
        appDurations[activeSample.bundleIdentifier] = appRecord

        if let domain = activeSample.websiteDomain {
            var websiteRecord = websiteDurations[domain] ?? WebsiteUsageRecord(domain: domain, duration: 0)
            websiteRecord.duration += delta
            websiteDurations[domain] = websiteRecord
        }
    }

    private mutating func updateSession(with nextSample: ActiveApplicationSample?, at date: Date) {
        if activeSample?.bundleIdentifier != nextSample?.bundleIdentifier {
            if let currentAppSessionStart {
                longestStretch = max(longestStretch, date.timeIntervalSince(currentAppSessionStart))
            }
            currentAppSessionStart = nextSample == nil ? nil : date
        }

        activeSample = nextSample
    }

    private mutating func finalizeCurrentSession(until date: Date) {
        if let currentAppSessionStart {
            longestStretch = max(longestStretch, max(0, date.timeIntervalSince(currentAppSessionStart)))
        }
    }

    private func nextDayBoundary(after dateKey: String, fallbackDate: Date, calendar: Calendar) -> Date {
        let currentDay = DateKeyFormatter.date(from: dateKey, calendar: calendar)
            ?? calendar.startOfDay(for: fallbackDate)
        return calendar.date(byAdding: .day, value: 1, to: currentDay)
            ?? calendar.startOfDay(for: fallbackDate)
    }

    private func normalizedSample(_ sample: ActiveApplicationSample?, selfBundleIdentifier: String) -> ActiveApplicationSample? {
        guard let sample, sample.bundleIdentifier != selfBundleIdentifier else {
            return nil
        }

        return sample
    }

    private func browserFallbackItems() -> [WebsiteUsageItem] {
        appDurations.values
            .filter { ActivityTimeConstants.supportedBrowserBundleIdentifiers.contains($0.bundleIdentifier) && $0.duration > 0 }
            .sorted {
                if $0.duration == $1.duration {
                    return $0.displayName < $1.displayName
                }
                return $0.duration > $1.duration
            }
            .map {
                WebsiteUsageItem(
                    id: "browser:\($0.bundleIdentifier)",
                    displayName: $0.displayName,
                    duration: $0.duration,
                    icon: .browser(bundleIdentifier: $0.bundleIdentifier)
                )
            }
    }
}

@MainActor
final class ForegroundAppTracker: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot

    private let sampler: ActiveApplicationSampler
    private let store: UsagePersisting
    private let calendar: Calendar
    private let saveInterval: TimeInterval
    private var accumulator: UsageAccumulator
    private var timer: Timer?
    private var lastSaveDate: Date?

    init(
        sampler: ActiveApplicationSampler,
        store: UsagePersisting,
        calendar: Calendar = .current,
        now: Date = Date(),
        saveInterval: TimeInterval = 10
    ) {
        self.sampler = sampler
        self.store = store
        self.calendar = calendar
        self.saveInterval = saveInterval

        try? store.pruneRecords(keepingMonthOf: now, calendar: calendar)
        let dateKey = DateKeyFormatter.string(from: now, calendar: calendar)
        let record = try? store.load(for: dateKey)
        let accumulator = UsageAccumulator(date: now, calendar: calendar, record: record ?? nil)
        self.accumulator = accumulator
        self.snapshot = accumulator.snapshot(at: now, calendar: calendar)
    }

    var trackingCalendar: Calendar {
        calendar
    }

    func start() {
        guard timer == nil else {
            return
        }

        refreshImmediately()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick(at: Date())
            }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        flush()
    }

    func refreshImmediately() {
        tick(at: Date())
    }

    func refresh(at date: Date) {
        tick(at: date)
    }

    func flush() {
        tick(at: Date())
        try? store.save(accumulator.record())
        try? store.pruneRecords(keepingMonthOf: Date(), calendar: calendar)
    }

    func resetToday() {
        resetToday(at: Date())
    }

    func resetToday(at date: Date) {
        accumulator.reset(for: date, calendar: calendar)
        snapshot = accumulator.snapshot(at: date, calendar: calendar)
        try? store.reset(dateKey: snapshot.dateKey)
    }

    func snapshot(for date: Date, currentDate: Date? = nil) -> UsageSnapshot {
        let referenceDate = currentDate ?? snapshot.capturedAt
        if calendar.isDate(date, inSameDayAs: snapshot.capturedAt) {
            return snapshot
        }

        let dateKey = DateKeyFormatter.string(from: date, calendar: calendar)
        let record = try? store.load(for: dateKey)
        return UsageSnapshot.history(
            for: date,
            currentDate: referenceDate,
            calendar: calendar,
            record: record ?? nil
        )
    }

    private func tick(at date: Date) {
        let update = accumulator.applyWithRollover(
            sample: sampler.sample(),
            at: date,
            calendar: calendar,
            selfBundleIdentifier: sampler.selfBundleIdentifier
        )
        if let completedRecord = update.completedRecord {
            try? store.save(completedRecord)
        }
        snapshot = update.snapshot
        saveIfNeeded(at: date)
    }

    private func saveIfNeeded(at date: Date) {
        if let lastSaveDate, date.timeIntervalSince(lastSaveDate) < saveInterval {
            return
        }

        try? store.save(accumulator.record())
        try? store.pruneRecords(keepingMonthOf: date, calendar: calendar)
        lastSaveDate = date
    }
}

@MainActor
final class OverlayPresentationController: ObservableObject {
    static let defaultExpandDelay = CompactOverlayMetrics.compactHoverExpandDelay
    static let defaultCollapseDelay = CompactOverlayMetrics.expandedHoverCollapseDelay

    @Published private(set) var state: OverlayPresentationState = .compact

    private let expandDelay: TimeInterval
    private let collapseDelay: TimeInterval
    private var expandTask: Task<Void, Never>?
    private var collapseTask: Task<Void, Never>?
    private var autoCollapseLockCount = 0

    init(
        expandDelay: TimeInterval = CompactOverlayMetrics.compactHoverExpandDelay,
        collapseDelay: TimeInterval = CompactOverlayMetrics.expandedHoverCollapseDelay
    ) {
        self.expandDelay = expandDelay
        self.collapseDelay = collapseDelay
    }

    deinit {
        expandTask?.cancel()
        collapseTask?.cancel()
    }

    func handleHoverEntered() {
        collapseTask?.cancel()
        collapseTask = nil

        guard state == .compact else {
            return
        }

        expandTask?.cancel()
        expandTask = Task { [weak self] in
            guard let self else {
                return
            }
            try? await Task.sleep(nanoseconds: Self.nanoseconds(from: self.expandDelay))
            guard Task.isCancelled == false else {
                return
            }
            await MainActor.run {
                self.state = .expanded
            }
        }
    }

    func handleHoverExited() {
        expandTask?.cancel()
        expandTask = nil

        guard state == .expanded else {
            return
        }

        scheduleCollapse()
    }

    func expandImmediately() {
        expandTask?.cancel()
        collapseTask?.cancel()
        expandTask = nil
        collapseTask = nil
        state = .expanded
    }

    func collapseImmediately() {
        expandTask?.cancel()
        collapseTask?.cancel()
        expandTask = nil
        collapseTask = nil
        state = .compact
    }

    func lockAutoCollapse() {
        autoCollapseLockCount += 1
        collapseTask?.cancel()
        collapseTask = nil
    }

    func unlockAutoCollapse() {
        autoCollapseLockCount = max(0, autoCollapseLockCount - 1)
    }

    private func scheduleCollapse() {
        collapseTask?.cancel()
        collapseTask = Task { [weak self] in
            guard let self else {
                return
            }
            try? await Task.sleep(nanoseconds: Self.nanoseconds(from: self.collapseDelay))
            guard Task.isCancelled == false else {
                return
            }
            await MainActor.run {
                guard self.autoCollapseLockCount == 0 else {
                    return
                }
                self.state = .compact
            }
        }
    }

    private static func nanoseconds(from delay: TimeInterval) -> UInt64 {
        UInt64(max(0, delay) * 1_000_000_000)
    }
}

@MainActor
final class ActivityViewModel: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot
    @Published private(set) var liveSnapshot: UsageSnapshot
    @Published private(set) var dateNavigation: ActivityDateNavigation
    @Published private(set) var activeTab: OverlayTab = .activity
    @Published private(set) var previousActiveTab: OverlayTab = .activity
    @Published private(set) var overlayPresentationState: OverlayPresentationState = .compact
    @Published private(set) var overlayDisplayMetrics: OverlayDisplayMetrics = .base
    @Published private(set) var compactMode: OverlayCompactMode = .activity

    let pomodoro: PomodoroController
    let media: MediaController

    private let tracker: ForegroundAppTracker
    private let overlayPresentation: OverlayPresentationController
    private let calendar: Calendar
    private var selectedDate: Date
    private var isMediaTrackPreviewVisible = false
    private var mediaTrackPreviewTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    deinit {
        mediaTrackPreviewTask?.cancel()
    }

    init(
        tracker: ForegroundAppTracker,
        pomodoro: PomodoroController,
        media: MediaController? = nil,
        overlayPresentation: OverlayPresentationController? = nil
    ) {
        let presentation = overlayPresentation ?? OverlayPresentationController()
        self.tracker = tracker
        self.pomodoro = pomodoro
        self.media = media ?? MediaController.preview()
        self.overlayPresentation = presentation
        self.calendar = tracker.trackingCalendar
        self.selectedDate = tracker.trackingCalendar.startOfDay(for: tracker.snapshot.capturedAt)
        self.snapshot = tracker.snapshot
        self.liveSnapshot = tracker.snapshot
        self.overlayPresentationState = presentation.state
        self.compactMode = Self.resolveCompactMode(
            pomodoroPhase: pomodoro.snapshot.phase,
            mediaSnapshot: self.media.snapshot,
            isMediaTrackPreviewVisible: false
        )
        self.dateNavigation = ActivityDateNavigation(
            selectedDate: selectedDate,
            currentDate: tracker.snapshot.capturedAt,
            calendar: tracker.trackingCalendar
        )

        tracker.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] liveSnapshot in
                guard let self else {
                    return
                }

                self.liveSnapshot = liveSnapshot
                if self.dateNavigation.isToday {
                    self.selectedDate = self.calendar.startOfDay(for: liveSnapshot.capturedAt)
                }
                self.refreshSelectedSnapshot(currentDate: liveSnapshot.capturedAt)
            }
            .store(in: &cancellables)

        presentation.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.overlayPresentationState = state
            }
            .store(in: &cancellables)

        self.media.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshCompactMode()
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        self.media.$trackChangeToken
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.showMediaTrackPreviewIfNeeded()
            }
            .store(in: &cancellables)

        self.pomodoro.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshCompactMode()
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    static func makeDefault() -> ActivityViewModel {
        let selfBundleIdentifier = Bundle.main.bundleIdentifier ?? "com.codex.ActivityTimeForNotch"
        let sampler = ActiveApplicationSampler(
            provider: SystemForegroundApplicationProvider(),
            browserResolver: AppleScriptBrowserActivityResolver(),
            selfBundleIdentifier: selfBundleIdentifier
        )
        let tracker = ForegroundAppTracker(
            sampler: sampler,
            store: FileUsageStore()
        )
        return ActivityViewModel(
            tracker: tracker,
            pomodoro: PomodoroController(store: FilePomodoroStore(), notifier: PomodoroNotificationService()),
            media: MediaController.makeDefault()
        )
    }

    static func preview(snapshot: UsageSnapshot = .preview) -> ActivityViewModel {
        let sampler = ActiveApplicationSampler(
            provider: MockForegroundApplicationProvider(),
            browserResolver: NullBrowserActivityResolver(),
            selfBundleIdentifier: "com.codex.ActivityTimeForNotch"
        )
        let tracker = ForegroundAppTracker(
            sampler: sampler,
            store: MemoryUsageStore(record: snapshot.recordRepresentation),
            now: snapshot.capturedAt
        )
        return ActivityViewModel(
            tracker: tracker,
            pomodoro: PomodoroController(store: MemoryPomodoroStore(), notifier: NullPomodoroNotifier(), now: snapshot.capturedAt),
            media: MediaController.preview()
        )
    }

    func start() {
        tracker.start()
        pomodoro.startClock()
        media.start()
    }

    func refreshImmediately() {
        tracker.refreshImmediately()
        pomodoro.refreshImmediately()
        media.refreshImmediately()
    }

    func flush() {
        tracker.flush()
        pomodoro.flush()
        media.flush()
    }

    func resetToday() {
        tracker.resetToday()
        liveSnapshot = tracker.snapshot
        refreshSelectedSnapshot(currentDate: tracker.snapshot.capturedAt)
    }

    func selectTab(_ tab: OverlayTab) {
        guard activeTab != tab else {
            return
        }

        previousActiveTab = activeTab
        activeTab = tab
        if tab == .activity {
            refreshSelectedSnapshot(currentDate: tracker.snapshot.capturedAt)
        } else if tab == .media {
            media.refreshImmediately()
        }
    }

    func selectPreviousDay() {
        selectPreviousDay(at: tracker.snapshot.capturedAt)
    }

    func selectPreviousDay(at currentDate: Date) {
        let navigation = ActivityDateNavigation(
            selectedDate: selectedDate,
            currentDate: currentDate,
            calendar: calendar
        )
        guard navigation.canSelectPreviousDay,
              let previousDate = calendar.date(byAdding: .day, value: -1, to: selectedDate) else {
            return
        }

        selectedDate = previousDate
        refreshSelectedSnapshot(currentDate: currentDate)
    }

    func selectNextDay() {
        selectNextDay(at: tracker.snapshot.capturedAt)
    }

    func selectNextDay(at currentDate: Date) {
        let navigation = ActivityDateNavigation(
            selectedDate: selectedDate,
            currentDate: currentDate,
            calendar: calendar
        )
        guard navigation.canSelectNextDay,
              let nextDate = calendar.date(byAdding: .day, value: 1, to: selectedDate) else {
            return
        }

        selectedDate = nextDate
        refreshSelectedSnapshot(currentDate: currentDate)
    }

    func handlePomodoroCancel() {
        if pomodoro.snapshot.phase == .idle {
            previousActiveTab = activeTab
            activeTab = .activity
        } else {
            pomodoro.cancel()
        }
    }

    func handleOverlayHoverEntered() {
        if overlayPresentationState == .compact {
            selectTab(compactMode.expandedTab)
        }
        overlayPresentation.handleHoverEntered()
    }

    func handleOverlayHoverExited() {
        overlayPresentation.handleHoverExited()
    }

    func expandOverlayImmediately() {
        selectTab(compactMode.expandedTab)
        overlayPresentation.expandImmediately()
    }

    func lockOverlayAutoCollapse() {
        overlayPresentation.lockAutoCollapse()
    }

    func unlockOverlayAutoCollapse() {
        overlayPresentation.unlockAutoCollapse()
    }

    func updateOverlayDisplayMetrics(_ metrics: OverlayDisplayMetrics) {
        overlayDisplayMetrics = metrics
    }

    func surfaceBaseSize(for state: OverlayPresentationState) -> CGSize {
        switch state {
        case .compact:
            return compactMode.surfaceSize
        case .expanded:
            return expandedSurfaceBaseSize
        }
    }

    func surfaceSize(for state: OverlayPresentationState, metrics: OverlayDisplayMetrics) -> CGSize {
        switch state {
        case .compact:
            return compactMode.surfaceSize(in: metrics)
        case .expanded:
            return metrics.scaledSize(expandedSurfaceBaseSize)
        }
    }

    func surfaceCornerRadius(for state: OverlayPresentationState, metrics: OverlayDisplayMetrics) -> CGFloat {
        switch state {
        case .compact:
            return compactMode.cornerRadius(in: metrics)
        case .expanded:
            return metrics.expandedCornerRadius
        }
    }

    var expandedSurfaceBaseSize: CGSize {
        switch activeTab {
        case .media:
            return media.snapshot.isLyricsVisible ? MediaPanelMetrics.lyricsSize : MediaPanelMetrics.defaultSize
        case .activity, .pomodoro:
            return CompactOverlayMetrics.expandedSize
        }
    }

    static func resolveCompactMode(
        pomodoroPhase: PomodoroPhase,
        mediaSnapshot: MediaSnapshot,
        isMediaTrackPreviewVisible: Bool
    ) -> OverlayCompactMode {
        if pomodoroPhase.hasCompactPriority {
            return .pomodoro
        }

        guard mediaSnapshot.isPlaying else {
            return .activity
        }

        return isMediaTrackPreviewVisible ? .mediaTrackPreview : .media
    }

    static func shouldShowMediaTrackPreview(
        overlayPresentationState: OverlayPresentationState,
        activeTab: OverlayTab,
        mediaSnapshot: MediaSnapshot,
        pomodoroPhase: PomodoroPhase
    ) -> Bool {
        guard mediaSnapshot.isPlaying, pomodoroPhase.hasCompactPriority == false else {
            return false
        }

        if overlayPresentationState == .expanded && activeTab == .media {
            return false
        }

        return true
    }

    private func showMediaTrackPreviewIfNeeded() {
        guard Self.shouldShowMediaTrackPreview(
            overlayPresentationState: overlayPresentationState,
            activeTab: activeTab,
            mediaSnapshot: media.snapshot,
            pomodoroPhase: pomodoro.snapshot.phase
        ) else {
            cancelMediaTrackPreview(updateCompactMode: true)
            return
        }

        mediaTrackPreviewTask?.cancel()
        isMediaTrackPreviewVisible = true
        refreshCompactMode()

        mediaTrackPreviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.nanoseconds(from: CompactOverlayMetrics.mediaTrackPreviewDuration))
            guard let self, Task.isCancelled == false else {
                return
            }

            self.isMediaTrackPreviewVisible = false
            self.mediaTrackPreviewTask = nil
            self.refreshCompactMode()
        }
    }

    private func cancelMediaTrackPreview(updateCompactMode: Bool) {
        mediaTrackPreviewTask?.cancel()
        mediaTrackPreviewTask = nil
        isMediaTrackPreviewVisible = false

        if updateCompactMode {
            refreshCompactMode()
        }
    }

    private func refreshCompactMode() {
        if pomodoro.snapshot.phase.hasCompactPriority || media.snapshot.isPlaying == false {
            mediaTrackPreviewTask?.cancel()
            mediaTrackPreviewTask = nil
            isMediaTrackPreviewVisible = false
        }

        let nextMode = Self.resolveCompactMode(
            pomodoroPhase: pomodoro.snapshot.phase,
            mediaSnapshot: media.snapshot,
            isMediaTrackPreviewVisible: isMediaTrackPreviewVisible
        )
        if compactMode != nextMode {
            compactMode = nextMode
        }
    }

    private static func nanoseconds(from delay: TimeInterval) -> UInt64 {
        UInt64(max(0, delay) * 1_000_000_000)
    }

    private func refreshSelectedSnapshot(currentDate: Date) {
        let currentStart = calendar.startOfDay(for: currentDate)
        let monthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: currentDate)
        ) ?? currentStart
        if selectedDate < monthStart || selectedDate > currentStart {
            selectedDate = currentStart
        }

        dateNavigation = ActivityDateNavigation(
            selectedDate: selectedDate,
            currentDate: currentDate,
            calendar: calendar
        )
        snapshot = tracker.snapshot(for: selectedDate, currentDate: currentDate)
    }
}

private struct MockForegroundApplicationProvider: ForegroundApplicationProviding {
    func frontmostApplication() -> NSRunningApplication? {
        nil
    }
}

final class MemoryUsageStore: UsagePersisting {
    private var records: [String: UsageDayRecord]

    init(record: UsageDayRecord? = nil) {
        if let record {
            self.records = [record.dateKey: record]
        } else {
            self.records = [:]
        }
    }

    var storageDescription: String {
        "Memory"
    }

    func load(for dateKey: String) throws -> UsageDayRecord? {
        records[dateKey]
    }

    func save(_ record: UsageDayRecord) throws {
        records[record.dateKey] = record
    }

    func reset(dateKey: String) throws {
        records.removeValue(forKey: dateKey)
    }

    func availableDateKeys() throws -> [String] {
        records.keys.sorted()
    }

    func pruneRecords(keepingMonthOf date: Date, calendar: Calendar = .current) throws {
        let targetComponents = calendar.dateComponents([.year, .month], from: date)
        for dateKey in records.keys {
            guard let recordDate = DateKeyFormatter.date(from: dateKey, calendar: calendar) else {
                continue
            }

            let recordComponents = calendar.dateComponents([.year, .month], from: recordDate)
            if recordComponents.year != targetComponents.year ||
                recordComponents.month != targetComponents.month {
                records.removeValue(forKey: dateKey)
            }
        }
    }
}

extension UsageSnapshot {
    static let preview: UsageSnapshot = {
        let calendar = Calendar(identifier: .gregorian)
        let date = Date.make(year: 2026, month: 4, day: 22, hour: 16, minute: 42, calendar: calendar)
        return UsageSnapshot(
            dateKey: DateKeyFormatter.string(from: date, calendar: calendar),
            capturedAt: date,
            totalUsage: (17 * 3600) + (21 * 60),
            elapsedToday: (20 * 3600) + (30 * 60),
            longestStretch: (1 * 3600) + (35 * 60),
            activeApplication: ActiveApplicationSample(
                bundleIdentifier: "com.figma.Desktop",
                displayName: "Figma",
                applicationURL: nil,
                websiteDomain: nil
            ),
            activeApplicationDuration: (5 * 3600) + (45 * 60),
            appItems: [
                ActivityUsageItem(bundleIdentifier: "com.figma.Desktop", displayName: "Figma", duration: (5 * 3600) + (45 * 60)),
                ActivityUsageItem(bundleIdentifier: "com.adobe.PremierePro", displayName: "Adobe Premiere", duration: (2 * 3600) + (24 * 60)),
                ActivityUsageItem(bundleIdentifier: "com.google.Chrome", displayName: "Chrome", duration: 40 * 60),
                ActivityUsageItem(bundleIdentifier: "com.spotify.client", displayName: "Spotify", duration: 15 * 60),
                ActivityUsageItem(bundleIdentifier: "others", displayName: "Others", duration: 9 * 60)
            ],
            websiteItems: [
                WebsiteUsageItem(id: "youtube.com", displayName: "youtube.com", duration: (3 * 3600) + (20 * 60), icon: .domain("youtube.com")),
                WebsiteUsageItem(id: "facebook.com", displayName: "facebook.com", duration: (1 * 3600) + (12 * 60), icon: .domain("facebook.com")),
                WebsiteUsageItem(id: "x.com", displayName: "x.com", duration: 45 * 60, icon: .domain("x.com")),
                WebsiteUsageItem(id: "tiktok.app", displayName: "tiktok.app", duration: 12 * 60, icon: .domain("tiktok.app"))
            ]
        )
    }()

    var recordRepresentation: UsageDayRecord {
        UsageDayRecord(
            dateKey: dateKey,
            apps: appItems.map {
                UsageEntry(identifier: $0.bundleIdentifier, displayName: $0.displayName, duration: $0.duration)
            },
            websites: websiteItems.map {
                UsageEntry(identifier: $0.id, displayName: $0.displayName, duration: $0.duration)
            },
            longestStretch: longestStretch
        )
    }
}
