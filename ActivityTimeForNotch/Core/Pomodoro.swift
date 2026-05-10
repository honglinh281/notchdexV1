import Combine
import Foundation
import UserNotifications

enum OverlayTab: Equatable {
    case media
    case activity
    case pomodoro

    var menuIndex: Int {
        switch self {
        case .media:
            return 0
        case .activity:
            return 1
        case .pomodoro:
            return 2
        }
    }
}

struct PomodoroSettings: Codable, Equatable {
    static let focusMinutePresets = [15, 25, 30, 45, 60, 90]
    static let focusMinuteRange = 15...90
    static let focusMinuteStep = 5
    static let breakSecondPresets = [30, 45, 60, 180, 300, 600, 900]
    static let cycleRange = 1...10

    var focusMinutes: Int
    var breakSeconds: Int
    var cycles: Int
    var autoStartBreak: Bool

    init(
        focusMinutes: Int = 25,
        breakSeconds: Int = 300,
        cycles: Int = 1,
        autoStartBreak: Bool = false
    ) {
        self.focusMinutes = focusMinutes
        self.breakSeconds = breakSeconds
        self.cycles = cycles
        self.autoStartBreak = autoStartBreak
    }

    private enum CodingKeys: String, CodingKey {
        case focusMinutes
        case breakSeconds
        case breakMinutes
        case cycles
        case autoStartBreak
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let focusMinutes = try container.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? 25
        let cycles = try container.decodeIfPresent(Int.self, forKey: .cycles) ?? 1
        let autoStartBreak = try container.decodeIfPresent(Bool.self, forKey: .autoStartBreak) ?? false

        let breakSeconds: Int
        if let decodedBreakSeconds = try container.decodeIfPresent(Int.self, forKey: .breakSeconds) {
            breakSeconds = decodedBreakSeconds
        } else if let decodedBreakMinutes = try container.decodeIfPresent(Int.self, forKey: .breakMinutes) {
            breakSeconds = decodedBreakMinutes * 60
        } else {
            breakSeconds = 300
        }

        self.init(
            focusMinutes: focusMinutes,
            breakSeconds: breakSeconds,
            cycles: cycles,
            autoStartBreak: autoStartBreak
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(focusMinutes, forKey: .focusMinutes)
        try container.encode(breakSeconds, forKey: .breakSeconds)
        try container.encode(cycles, forKey: .cycles)
        try container.encode(autoStartBreak, forKey: .autoStartBreak)
    }

    var normalized: PomodoroSettings {
        PomodoroSettings(
            focusMinutes: steppedValue(
                focusMinutes,
                in: Self.focusMinuteRange,
                step: Self.focusMinuteStep
            ),
            breakSeconds: nearestValue(breakSeconds, in: Self.breakSecondPresets),
            cycles: min(max(cycles, Self.cycleRange.lowerBound), Self.cycleRange.upperBound),
            autoStartBreak: autoStartBreak
        )
    }

    var focusDuration: TimeInterval {
        TimeInterval(focusMinutes * 60)
    }

    var breakDuration: TimeInterval {
        TimeInterval(breakSeconds)
    }

    private func nearestValue(_ value: Int, in presets: [Int]) -> Int {
        presets.min { abs($0 - value) < abs($1 - value) } ?? value
    }

    private func steppedValue(_ value: Int, in range: ClosedRange<Int>, step: Int) -> Int {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        let offset = clamped - range.lowerBound
        let steppedOffset = Int((Double(offset) / Double(step)).rounded()) * step
        return min(max(range.lowerBound + steppedOffset, range.lowerBound), range.upperBound)
    }
}

struct PomodoroSettingsOption: Identifiable, Equatable {
    let value: Int
    let title: String

    var id: Int {
        value
    }
}

enum PomodoroSettingsMenuModel {
    static func focusOptions() -> [PomodoroSettingsOption] {
        PomodoroSettings.focusMinutePresets.map {
            PomodoroSettingsOption(value: $0, title: PomodoroDurationFormatter.minutes($0))
        }
    }

    static func breakOptions() -> [PomodoroSettingsOption] {
        PomodoroSettings.breakSecondPresets.map {
            PomodoroSettingsOption(value: $0, title: PomodoroDurationFormatter.seconds($0))
        }
    }

    static func cycleOptions() -> [PomodoroSettingsOption] {
        PomodoroSettings.cycleRange.map {
            PomodoroSettingsOption(value: $0, title: PomodoroDurationFormatter.cycles($0))
        }
    }

    static func focusValue(_ minutes: Int) -> String {
        if minutes == 25 {
            return "25 minutes (Default)"
        }
        return PomodoroDurationFormatter.minutes(minutes)
    }

    static func breakValue(_ seconds: Int) -> String {
        PomodoroDurationFormatter.seconds(seconds)
    }

    static func cycleValue(_ cycles: Int) -> String {
        PomodoroDurationFormatter.cycles(cycles)
    }
}

enum PomodoroPhase: String, Codable, Equatable {
    case idle
    case focus
    case breakPhase = "break"
    case paused
    case breakReady
    case nextFocusReady
    case completed

    var hasCompactPriority: Bool {
        switch self {
        case .focus, .breakPhase, .paused, .breakReady, .nextFocusReady:
            return true
        case .idle, .completed:
            return false
        }
    }
}

struct PomodoroSession: Codable, Equatable {
    var phase: PomodoroPhase
    var cycleIndex: Int
    var phaseEndsAt: Date?
    var pausedPhase: PomodoroPhase?
    var pausedRemainingTime: TimeInterval?

    init(
        phase: PomodoroPhase,
        cycleIndex: Int = 1,
        phaseEndsAt: Date? = nil,
        pausedPhase: PomodoroPhase? = nil,
        pausedRemainingTime: TimeInterval? = nil
    ) {
        self.phase = phase
        self.cycleIndex = cycleIndex
        self.phaseEndsAt = phaseEndsAt
        self.pausedPhase = pausedPhase
        self.pausedRemainingTime = pausedRemainingTime
    }
}

struct PomodoroState: Codable, Equatable {
    var settings: PomodoroSettings
    var session: PomodoroSession?

    init(settings: PomodoroSettings = PomodoroSettings(), session: PomodoroSession? = nil) {
        self.settings = settings.normalized
        self.session = session
    }

    var normalized: PomodoroState {
        PomodoroState(settings: settings.normalized, session: session)
    }
}

struct PomodoroSnapshot: Equatable {
    var settings: PomodoroSettings
    var phase: PomodoroPhase
    var activeCycle: Int
    var totalCycles: Int
    var formattedTime: String
    var label: String
    var primaryButtonTitle: String
    var isSettingsEditable: Bool
    var isPrimaryEmphasized: Bool
}

enum PomodoroEvent: Equatable {
    case focusCompleted(cycle: Int)
    case breakCompleted(cycle: Int)
    case sessionCompleted
}

enum PomodoroEngine {
    static func snapshot(from state: PomodoroState, at date: Date) -> PomodoroSnapshot {
        let settings = state.settings.normalized
        let session = state.session
        let phase = session?.phase ?? .idle
        let remaining = remainingTime(for: session, settings: settings, at: date)

        return PomodoroSnapshot(
            settings: settings,
            phase: phase,
            activeCycle: session?.cycleIndex ?? 1,
            totalCycles: settings.cycles,
            formattedTime: PomodoroTimeFormatter.clock(remaining),
            label: label(for: phase, cycleIndex: session?.cycleIndex ?? 1, totalCycles: settings.cycles),
            primaryButtonTitle: primaryButtonTitle(for: phase),
            isSettingsEditable: phase == .idle || phase == .completed,
            isPrimaryEmphasized: true
        )
    }

    static func start(_ state: inout PomodoroState, at date: Date) -> [PomodoroEvent] {
        state.settings = state.settings.normalized

        switch state.session?.phase {
        case .breakReady:
            state.session = PomodoroSession(
                phase: .breakPhase,
                cycleIndex: state.session?.cycleIndex ?? 1,
                phaseEndsAt: date.addingTimeInterval(state.settings.breakDuration)
            )
        case .nextFocusReady:
            state.session = PomodoroSession(
                phase: .focus,
                cycleIndex: state.session?.cycleIndex ?? 1,
                phaseEndsAt: date.addingTimeInterval(state.settings.focusDuration)
            )
        default:
            state.session = PomodoroSession(
                phase: .focus,
                cycleIndex: 1,
                phaseEndsAt: date.addingTimeInterval(state.settings.focusDuration)
            )
        }

        return []
    }

    static func pause(_ state: inout PomodoroState, at date: Date) -> [PomodoroEvent] {
        guard let session = state.session,
              session.phase == .focus || session.phase == .breakPhase,
              let phaseEndsAt = session.phaseEndsAt else {
            return []
        }

        state.session = PomodoroSession(
            phase: .paused,
            cycleIndex: session.cycleIndex,
            pausedPhase: session.phase,
            pausedRemainingTime: max(0, phaseEndsAt.timeIntervalSince(date))
        )

        return []
    }

    static func resume(_ state: inout PomodoroState, at date: Date) -> [PomodoroEvent] {
        guard let session = state.session,
              session.phase == .paused,
              let pausedPhase = session.pausedPhase,
              let pausedRemainingTime = session.pausedRemainingTime else {
            return []
        }

        state.session = PomodoroSession(
            phase: pausedPhase,
            cycleIndex: session.cycleIndex,
            phaseEndsAt: date.addingTimeInterval(max(0, pausedRemainingTime))
        )

        return advance(&state, at: date)
    }

    static func cancel(_ state: inout PomodoroState) -> [PomodoroEvent] {
        state.session = nil
        return []
    }

    static func advance(_ state: inout PomodoroState, at date: Date) -> [PomodoroEvent] {
        state.settings = state.settings.normalized
        var events: [PomodoroEvent] = []

        while let session = state.session,
              let phaseEndsAt = session.phaseEndsAt,
              phaseEndsAt <= date {
            switch session.phase {
            case .focus:
                events.append(.focusCompleted(cycle: session.cycleIndex))
                if state.settings.autoStartBreak {
                    state.session = PomodoroSession(
                        phase: .breakPhase,
                        cycleIndex: session.cycleIndex,
                        phaseEndsAt: phaseEndsAt.addingTimeInterval(state.settings.breakDuration)
                    )
                } else {
                    state.session = PomodoroSession(phase: .breakReady, cycleIndex: session.cycleIndex)
                }
            case .breakPhase:
                events.append(.breakCompleted(cycle: session.cycleIndex))
                if session.cycleIndex >= state.settings.cycles {
                    events.append(.sessionCompleted)
                    state.session = PomodoroSession(phase: .completed, cycleIndex: session.cycleIndex)
                } else {
                    state.session = PomodoroSession(phase: .nextFocusReady, cycleIndex: session.cycleIndex + 1)
                }
            default:
                return events
            }
        }

        return events
    }

    static func setFocusMinutes(_ minutes: Int, in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.focusMinutes = normalizedFocusMinutes(minutes)
    }

    static func setBreakSeconds(_ seconds: Int, in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.breakSeconds = nearestPreset(seconds, in: PomodoroSettings.breakSecondPresets)
    }

    static func setCycles(_ cycles: Int, in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.cycles = min(max(cycles, PomodoroSettings.cycleRange.lowerBound), PomodoroSettings.cycleRange.upperBound)
    }

    static func setAutoStartBreak(_ enabled: Bool, in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.autoStartBreak = enabled
    }

    static func stepFocusMinutes(_ delta: Int, in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        let currentMinutes = normalizedFocusMinutes(state.settings.focusMinutes)
        state.settings.focusMinutes = min(
            max(
                currentMinutes + (delta * PomodoroSettings.focusMinuteStep),
                PomodoroSettings.focusMinuteRange.lowerBound
            ),
            PomodoroSettings.focusMinuteRange.upperBound
        )
    }

    static func stepBreakSeconds(_ delta: Int, in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.breakSeconds = steppedValue(
            state.settings.breakSeconds,
            delta: delta,
            presets: PomodoroSettings.breakSecondPresets
        )
    }

    static func stepCycles(_ delta: Int, in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.cycles = min(
            max(state.settings.cycles + delta, PomodoroSettings.cycleRange.lowerBound),
            PomodoroSettings.cycleRange.upperBound
        )
    }

    static func cycleFocusMinutes(in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.focusMinutes = cycledValue(state.settings.focusMinutes, presets: PomodoroSettings.focusMinutePresets)
    }

    static func cycleBreakSeconds(in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.breakSeconds = cycledValue(state.settings.breakSeconds, presets: PomodoroSettings.breakSecondPresets)
    }

    static func cycleCycles(in state: inout PomodoroState) {
        guard canEditSettings(state) else {
            return
        }
        state.settings.cycles = state.settings.cycles >= PomodoroSettings.cycleRange.upperBound
            ? PomodoroSettings.cycleRange.lowerBound
            : state.settings.cycles + 1
    }

    private static func remainingTime(for session: PomodoroSession?, settings: PomodoroSettings, at date: Date) -> TimeInterval {
        guard let session else {
            return settings.focusDuration
        }

        switch session.phase {
        case .focus, .breakPhase:
            return max(0, session.phaseEndsAt?.timeIntervalSince(date) ?? 0)
        case .paused:
            return max(0, session.pausedRemainingTime ?? 0)
        case .breakReady:
            return settings.breakDuration
        case .nextFocusReady:
            return settings.focusDuration
        case .completed:
            return 0
        case .idle:
            return settings.focusDuration
        }
    }

    private static func label(for phase: PomodoroPhase, cycleIndex: Int, totalCycles: Int) -> String {
        switch phase {
        case .idle:
            return "Ready to focus"
        case .focus:
            return "Focusing..."
        case .breakPhase:
            return "Break time"
        case .paused:
            return "Paused"
        case .breakReady:
            return "Ready for break"
        case .nextFocusReady:
            return "Cycle \(cycleIndex) of \(totalCycles)"
        case .completed:
            return "Session complete"
        }
    }

    private static func primaryButtonTitle(for phase: PomodoroPhase) -> String {
        switch phase {
        case .idle:
            return "Start"
        case .focus, .breakPhase:
            return "Pause"
        case .paused:
            return "Resume"
        case .breakReady:
            return "Start Break"
        case .nextFocusReady:
            return "Start Focus"
        case .completed:
            return "Start New"
        }
    }

    private static func canEditSettings(_ state: PomodoroState) -> Bool {
        guard let phase = state.session?.phase else {
            return true
        }
        return phase == .idle || phase == .completed
    }

    private static func steppedValue(_ value: Int, delta: Int, presets: [Int]) -> Int {
        let nearest = nearestPreset(value, in: presets)
        guard let index = presets.firstIndex(of: nearest) else {
            return nearest
        }
        let nextIndex = min(max(index + delta, 0), presets.count - 1)
        return presets[nextIndex]
    }

    private static func cycledValue(_ value: Int, presets: [Int]) -> Int {
        let nearest = nearestPreset(value, in: presets)
        guard let index = presets.firstIndex(of: nearest) else {
            return nearest
        }
        return presets[(index + 1) % presets.count]
    }

    private static func nearestPreset(_ value: Int, in presets: [Int]) -> Int {
        presets.min { abs($0 - value) < abs($1 - value) } ?? value
    }

    private static func normalizedFocusMinutes(_ minutes: Int) -> Int {
        let range = PomodoroSettings.focusMinuteRange
        let step = PomodoroSettings.focusMinuteStep
        let clamped = min(max(minutes, range.lowerBound), range.upperBound)
        let offset = clamped - range.lowerBound
        let steppedOffset = Int((Double(offset) / Double(step)).rounded()) * step
        return min(max(range.lowerBound + steppedOffset, range.lowerBound), range.upperBound)
    }
}

enum PomodoroTimeFormatter {
    static func clock(_ duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration.rounded(.up)))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

enum PomodoroCompactIcon: Equatable {
    case timer
    case coffee
}

enum PomodoroCompactIconModel {
    static func icon(for phase: PomodoroPhase) -> PomodoroCompactIcon {
        phase == .breakPhase ? .coffee : .timer
    }
}

enum PomodoroCompactTimeFormatter {
    static func remaining(_ duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration.rounded(.up)))
        guard totalSeconds > 0 else {
            return "0s"
        }

        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60

        if minutes > 0, seconds > 0 {
            return "\(minutes)m\(seconds)s"
        }
        if minutes > 0 {
            return "\(minutes)m"
        }
        return "\(seconds)s"
    }

    static func clock(_ value: String) -> String {
        let components = value.split(separator: ":").compactMap { Int($0) }
        guard components.count == 2 else {
            return value
        }

        return remaining(TimeInterval((components[0] * 60) + components[1]))
    }
}

enum PomodoroDurationFormatter {
    static func minutes(_ minutes: Int) -> String {
        minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }

    static func seconds(_ seconds: Int) -> String {
        if seconds < 60 {
            return seconds == 1 ? "1 second" : "\(seconds) seconds"
        }

        let minutes = seconds / 60
        return Self.minutes(minutes)
    }

    static func cycles(_ cycles: Int) -> String {
        cycles == 1 ? "1 cycle" : "\(cycles) cycles"
    }
}

struct PomodoroClockDigits: Equatable {
    let minutes: [Character]
    let seconds: [Character]

    static func from(_ value: String) -> PomodoroClockDigits {
        parse(value) ?? PomodoroClockDigits(minutes: Array("00"), seconds: Array("00"))
    }

    var digits: [Character] {
        minutes + seconds
    }

    fileprivate static func parse(_ value: String) -> PomodoroClockDigits? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let minuteValue = Int(parts[0]),
              let secondValue = Int(parts[1]) else {
            return nil
        }

        let clampedMinutes = min(max(minuteValue, 0), 99)
        let clampedSeconds = min(max(secondValue, 0), 59)

        return PomodoroClockDigits(
            minutes: Array(String(format: "%02d", clampedMinutes)),
            seconds: Array(String(format: "%02d", clampedSeconds))
        )
    }
}

enum SlidingTimerDiff {
    static func changedDigitIndices(previous: String, current: String) -> [Int] {
        guard let previousDigits = PomodoroClockDigits.parse(previous),
              let currentDigits = PomodoroClockDigits.parse(current) else {
            return Array(PomodoroClockDigits.from(current).digits.indices)
        }

        let previousCharacters = previousDigits.digits
        let currentCharacters = currentDigits.digits

        guard previousCharacters.count == currentCharacters.count else {
            return Array(currentCharacters.indices)
        }

        return currentCharacters.indices.filter {
            previousCharacters[$0] != currentCharacters[$0]
        }
    }
}

protocol PomodoroPersisting {
    var storageDescription: String { get }
    func load() throws -> PomodoroState?
    func save(_ state: PomodoroState) throws
    func reset() throws
}

struct FilePomodoroStore: PomodoroPersisting {
    private let rootDirectory: URL
    private let fileManager: FileManager

    init(
        rootDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        if let rootDirectory {
            self.rootDirectory = rootDirectory
        } else {
            self.rootDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("ActivityTimeForNotch", isDirectory: true)
        }
    }

    var storageDescription: String {
        fileURL.path
    }

    func load() throws -> PomodoroState? {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(PomodoroState.self, from: data).normalized
    }

    func save(_ state: PomodoroState) throws {
        try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        let data = try JSONEncoder.pomodoro.encode(state.normalized)
        try data.write(to: fileURL, options: .atomic)
    }

    func reset() throws {
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
        }
    }

    private var fileURL: URL {
        rootDirectory.appendingPathComponent("pomodoro.json")
    }
}

struct MemoryPomodoroStore: PomodoroPersisting {
    var state: PomodoroState?

    var storageDescription: String {
        "Memory"
    }

    func load() throws -> PomodoroState? {
        state
    }

    func save(_ state: PomodoroState) throws {}

    func reset() throws {}
}

protocol PomodoroNotifying {
    func send(events: [PomodoroEvent])
}

struct NullPomodoroNotifier: PomodoroNotifying {
    func send(events: [PomodoroEvent]) {}
}

final class PomodoroNotificationService: PomodoroNotifying {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func send(events: [PomodoroEvent]) {
        guard events.isEmpty == false else {
            return
        }

        center.getNotificationSettings { [center] settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                Self.enqueue(events: events, center: center)
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted {
                        Self.enqueue(events: events, center: center)
                    }
                }
            case .denied:
                break
            @unknown default:
                break
            }
        }
    }

    private static func enqueue(events: [PomodoroEvent], center: UNUserNotificationCenter) {
        for event in events {
            let content = UNMutableNotificationContent()
            content.title = title(for: event)
            content.body = body(for: event)
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "pomodoro-\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    private static func title(for event: PomodoroEvent) -> String {
        switch event {
        case .focusCompleted:
            return "Focus complete"
        case .breakCompleted:
            return "Break complete"
        case .sessionCompleted:
            return "Pomodoro complete"
        }
    }

    private static func body(for event: PomodoroEvent) -> String {
        switch event {
        case .focusCompleted(let cycle):
            return "Cycle \(cycle) focus time is done."
        case .breakCompleted(let cycle):
            return "Cycle \(cycle) break is done."
        case .sessionCompleted:
            return "Your Pomodoro session is complete."
        }
    }
}

@MainActor
final class PomodoroController: ObservableObject {
    @Published private(set) var snapshot: PomodoroSnapshot

    private var state: PomodoroState
    private let store: PomodoroPersisting
    private let notifier: PomodoroNotifying
    private var timer: Timer?

    init(
        store: PomodoroPersisting = FilePomodoroStore(),
        notifier: PomodoroNotifying = PomodoroNotificationService(),
        now: Date = Date()
    ) {
        self.store = store
        self.notifier = notifier
        self.state = (try? store.load()) ?? PomodoroState()
        self.snapshot = PomodoroEngine.snapshot(from: state, at: now)
        refresh(at: now)
    }

    func startClock() {
        guard timer == nil else {
            return
        }

        refresh(at: Date())
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh(at: Date())
            }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stopClock() {
        timer?.invalidate()
        timer = nil
        flush()
    }

    func refreshImmediately() {
        refresh(at: Date())
    }

    func flush() {
        refresh(at: Date())
        persist()
    }

    func primaryAction() {
        switch state.session?.phase {
        case .focus, .breakPhase:
            apply { PomodoroEngine.pause(&$0, at: Date()) }
        case .paused:
            apply { PomodoroEngine.resume(&$0, at: Date()) }
        default:
            apply { PomodoroEngine.start(&$0, at: Date()) }
        }
    }

    func cancel() {
        apply { PomodoroEngine.cancel(&$0) }
    }

    func stepFocusMinutes(_ delta: Int) {
        mutateSettings {
            PomodoroEngine.stepFocusMinutes(delta, in: &$0)
        }
    }

    func stepBreakSeconds(_ delta: Int) {
        mutateSettings {
            PomodoroEngine.stepBreakSeconds(delta, in: &$0)
        }
    }

    func stepCycles(_ delta: Int) {
        mutateSettings {
            PomodoroEngine.stepCycles(delta, in: &$0)
        }
    }

    func cycleFocusMinutes() {
        mutateSettings {
            PomodoroEngine.cycleFocusMinutes(in: &$0)
        }
    }

    func cycleBreakSeconds() {
        mutateSettings {
            PomodoroEngine.cycleBreakSeconds(in: &$0)
        }
    }

    func cycleCycles() {
        mutateSettings {
            PomodoroEngine.cycleCycles(in: &$0)
        }
    }

    func setFocusMinutes(_ minutes: Int) {
        mutateSettings {
            PomodoroEngine.setFocusMinutes(minutes, in: &$0)
        }
    }

    func setBreakSeconds(_ seconds: Int) {
        mutateSettings {
            PomodoroEngine.setBreakSeconds(seconds, in: &$0)
        }
    }

    func setCycles(_ cycles: Int) {
        mutateSettings {
            PomodoroEngine.setCycles(cycles, in: &$0)
        }
    }

    func setAutoStartBreak(_ enabled: Bool) {
        mutateSettings {
            PomodoroEngine.setAutoStartBreak(enabled, in: &$0)
        }
    }

    private func mutateSettings(_ mutate: (inout PomodoroState) -> Void) {
        mutate(&state)
        refreshSnapshot(at: Date())
        persist()
    }

    private func apply(_ action: (inout PomodoroState) -> [PomodoroEvent]) {
        let events = action(&state)
        refreshSnapshot(at: Date())
        persist()
        notifier.send(events: events)
    }

    private func refresh(at date: Date) {
        let events = PomodoroEngine.advance(&state, at: date)
        refreshSnapshot(at: date)
        if events.isEmpty == false {
            persist()
        }
        notifier.send(events: events)
    }

    private func refreshSnapshot(at date: Date) {
        snapshot = PomodoroEngine.snapshot(from: state, at: date)
    }

    private func persist() {
        try? store.save(state)
    }
}

private extension JSONEncoder {
    static var pomodoro: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
