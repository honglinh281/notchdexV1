import XCTest

final class PomodoroTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    func testStartPauseResumeAndCancel() {
        var state = PomodoroState(settings: PomodoroSettings(focusMinutes: 25, breakSeconds: 300, cycles: 1))
        let start = date(hour: 9)

        _ = PomodoroEngine.start(&state, at: start)
        XCTAssertEqual(state.session?.phase, .focus)
        XCTAssertEqual(PomodoroEngine.snapshot(from: state, at: start).formattedTime, "25:00")

        _ = PomodoroEngine.pause(&state, at: date(hour: 9, minute: 10))
        XCTAssertEqual(state.session?.phase, .paused)
        XCTAssertEqual(state.session?.pausedRemainingTime ?? 0, 15 * 60, accuracy: 0.1)

        _ = PomodoroEngine.resume(&state, at: date(hour: 9, minute: 12))
        XCTAssertEqual(state.session?.phase, .focus)
        XCTAssertEqual(state.session?.phaseEndsAt, date(hour: 9, minute: 27))

        _ = PomodoroEngine.cancel(&state)
        XCTAssertNil(state.session)
        XCTAssertEqual(PomodoroEngine.snapshot(from: state, at: start).phase, .idle)
    }

    func testSnapshotLabelsForIdleAndFocus() {
        var state = PomodoroState(settings: PomodoroSettings(focusMinutes: 25, breakSeconds: 300, cycles: 1))
        let start = date(hour: 9)

        XCTAssertEqual(PomodoroEngine.snapshot(from: state, at: start).label, "Ready to focus")

        _ = PomodoroEngine.start(&state, at: start)
        XCTAssertEqual(PomodoroEngine.snapshot(from: state, at: start).label, "Focusing...")
    }

    func testFocusCompletionWaitsForBreakWhenAutoStartIsOff() {
        var state = PomodoroState(
            settings: PomodoroSettings(focusMinutes: 25, breakSeconds: 300, cycles: 1, autoStartBreak: false)
        )
        _ = PomodoroEngine.start(&state, at: date(hour: 9))

        let events = PomodoroEngine.advance(&state, at: date(hour: 9, minute: 25))

        XCTAssertEqual(events, [.focusCompleted(cycle: 1)])
        XCTAssertEqual(state.session?.phase, .breakReady)
        XCTAssertEqual(PomodoroEngine.snapshot(from: state, at: date(hour: 9, minute: 25)).formattedTime, "05:00")
    }

    func testFocusCompletionAutoStartsBreak() {
        var state = PomodoroState(
            settings: PomodoroSettings(focusMinutes: 25, breakSeconds: 300, cycles: 1, autoStartBreak: true)
        )
        _ = PomodoroEngine.start(&state, at: date(hour: 9))

        let events = PomodoroEngine.advance(&state, at: date(hour: 9, minute: 25))

        XCTAssertEqual(events, [.focusCompleted(cycle: 1)])
        XCTAssertEqual(state.session?.phase, .breakPhase)
        XCTAssertEqual(state.session?.phaseEndsAt, date(hour: 9, minute: 30))
    }

    func testMultiCycleProgressionCompletesAfterFinalBreak() {
        var state = PomodoroState(
            settings: PomodoroSettings(focusMinutes: 25, breakSeconds: 300, cycles: 2, autoStartBreak: true)
        )
        _ = PomodoroEngine.start(&state, at: date(hour: 9))

        var events = PomodoroEngine.advance(&state, at: date(hour: 9, minute: 30))
        XCTAssertEqual(events, [.focusCompleted(cycle: 1), .breakCompleted(cycle: 1)])
        XCTAssertEqual(state.session?.phase, .nextFocusReady)
        XCTAssertEqual(state.session?.cycleIndex, 2)

        _ = PomodoroEngine.start(&state, at: date(hour: 9, minute: 31))
        events = PomodoroEngine.advance(&state, at: date(hour: 10, minute: 1))
        XCTAssertEqual(events, [.focusCompleted(cycle: 2), .breakCompleted(cycle: 2), .sessionCompleted])
        XCTAssertEqual(state.session?.phase, .completed)
    }

    func testDateBasedCatchUpStopsAtManualBoundary() {
        var state = PomodoroState(
            settings: PomodoroSettings(focusMinutes: 25, breakSeconds: 300, cycles: 3, autoStartBreak: true)
        )
        _ = PomodoroEngine.start(&state, at: date(hour: 9))

        let events = PomodoroEngine.advance(&state, at: date(hour: 12))

        XCTAssertEqual(events, [.focusCompleted(cycle: 1), .breakCompleted(cycle: 1)])
        XCTAssertEqual(state.session?.phase, .nextFocusReady)
        XCTAssertEqual(state.session?.cycleIndex, 2)
    }

    func testPersistenceRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = FilePomodoroStore(rootDirectory: directory)
        let state = PomodoroState(
            settings: PomodoroSettings(focusMinutes: 30, breakSeconds: 900, cycles: 3, autoStartBreak: true),
            session: PomodoroSession(
                phase: .focus,
                cycleIndex: 2,
                phaseEndsAt: date(hour: 10)
            )
        )

        try store.save(state)
        let savedJSON = String(
            data: try Data(contentsOf: directory.appendingPathComponent("pomodoro.json")),
            encoding: .utf8
        )
        XCTAssertEqual(savedJSON?.contains("\"breakSeconds\""), true)
        XCTAssertEqual(savedJSON?.contains("\"breakMinutes\""), false)
        XCTAssertEqual(try store.load(), state)

        try store.reset()
        XCTAssertNil(try store.load())
    }

    func testPresetBounds() {
        var state = PomodoroState(settings: PomodoroSettings(focusMinutes: 25, breakSeconds: 300, cycles: 1))

        XCTAssertEqual(PomodoroSettings.focusMinutePresets, [15, 25, 30, 45, 60, 90])
        XCTAssertEqual(PomodoroSettings.focusMinuteRange.lowerBound, 15)
        XCTAssertEqual(PomodoroSettings.focusMinuteRange.upperBound, 90)
        XCTAssertEqual(PomodoroSettings.focusMinuteStep, 5)
        XCTAssertEqual(PomodoroSettings.breakSecondPresets, [30, 45, 60, 180, 300, 600, 900])
        XCTAssertEqual(PomodoroSettings.cycleRange.lowerBound, 1)
        XCTAssertEqual(PomodoroSettings.cycleRange.upperBound, 10)

        PomodoroEngine.stepFocusMinutes(-10, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 15)

        PomodoroEngine.stepFocusMinutes(100, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 90)

        PomodoroEngine.stepBreakSeconds(-10, in: &state)
        XCTAssertEqual(state.settings.breakSeconds, 30)

        PomodoroEngine.stepBreakSeconds(100, in: &state)
        XCTAssertEqual(state.settings.breakSeconds, 900)

        PomodoroEngine.stepCycles(-10, in: &state)
        XCTAssertEqual(state.settings.cycles, 1)

        PomodoroEngine.stepCycles(100, in: &state)
        XCTAssertEqual(state.settings.cycles, 10)
    }

    func testFocusStepButtonsUseFiveMinuteCustomIncrements() {
        var state = PomodoroState(settings: PomodoroSettings(focusMinutes: 30, breakSeconds: 300, cycles: 1))

        PomodoroEngine.stepFocusMinutes(1, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 35)
        XCTAssertEqual(PomodoroEngine.snapshot(from: state, at: date(hour: 9)).formattedTime, "35:00")

        PomodoroEngine.stepFocusMinutes(1, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 40)

        PomodoroEngine.stepFocusMinutes(-1, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 35)
    }

    func testCustomFocusMinutesClampToFiveMinuteBounds() {
        var state = PomodoroState(settings: PomodoroSettings(focusMinutes: 35, breakSeconds: 300, cycles: 1))

        PomodoroEngine.stepFocusMinutes(-10, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 15)

        PomodoroEngine.stepFocusMinutes(100, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 90)

        PomodoroEngine.setFocusMinutes(37, in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 35)
    }

    func testCustomFocusMinutesPersistWithoutSnappingToPreset() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = FilePomodoroStore(rootDirectory: directory)
        let state = PomodoroState(settings: PomodoroSettings(focusMinutes: 35, breakSeconds: 300, cycles: 1))

        try store.save(state)

        XCTAssertEqual(try store.load()?.settings.focusMinutes, 35)
    }

    func testPresetRowsCycleValues() {
        var state = PomodoroState(settings: PomodoroSettings(focusMinutes: 90, breakSeconds: 900, cycles: 10))

        PomodoroEngine.cycleFocusMinutes(in: &state)
        PomodoroEngine.cycleBreakSeconds(in: &state)
        PomodoroEngine.cycleCycles(in: &state)

        XCTAssertEqual(state.settings.focusMinutes, 15)
        XCTAssertEqual(state.settings.breakSeconds, 30)
        XCTAssertEqual(state.settings.cycles, 1)

        PomodoroEngine.cycleFocusMinutes(in: &state)
        XCTAssertEqual(state.settings.focusMinutes, 25)

        PomodoroEngine.cycleBreakSeconds(in: &state)
        XCTAssertEqual(state.settings.breakSeconds, 45)

        PomodoroEngine.cycleBreakSeconds(in: &state)
        XCTAssertEqual(state.settings.breakSeconds, 60)

        PomodoroEngine.cycleBreakSeconds(in: &state)
        XCTAssertEqual(state.settings.breakSeconds, 180)
    }

    func testOldPersistedBreakMinutesMigratesToBreakSeconds() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("pomodoro.json")
        let legacyJSON = """
        {
          "settings": {
            "focusMinutes": 25,
            "breakMinutes": 15,
            "cycles": 3,
            "autoStartBreak": true
          }
        }
        """
        try Data(legacyJSON.utf8).write(to: fileURL)

        let loaded = try FilePomodoroStore(rootDirectory: directory).load()

        XCTAssertEqual(loaded?.settings.breakSeconds, 900)
        XCTAssertEqual(loaded?.settings.focusMinutes, 25)
        XCTAssertEqual(loaded?.settings.cycles, 3)
        XCTAssertEqual(loaded?.settings.autoStartBreak, true)
    }

    func testDurationFormattingUsesSecondsAndMinutes() {
        XCTAssertEqual(PomodoroDurationFormatter.seconds(30), "30 seconds")
        XCTAssertEqual(PomodoroDurationFormatter.seconds(45), "45 seconds")
        XCTAssertEqual(PomodoroDurationFormatter.seconds(60), "1 minute")
        XCTAssertEqual(PomodoroDurationFormatter.seconds(180), "3 minutes")
        XCTAssertEqual(PomodoroDurationFormatter.seconds(300), "5 minutes")
        XCTAssertEqual(PomodoroDurationFormatter.seconds(600), "10 minutes")
        XCTAssertEqual(PomodoroDurationFormatter.seconds(900), "15 minutes")
        XCTAssertEqual(PomodoroDurationFormatter.minutes(90), "90 minutes")
        XCTAssertEqual(PomodoroDurationFormatter.cycles(1), "1 cycle")
        XCTAssertEqual(PomodoroDurationFormatter.cycles(10), "10 cycles")
    }

    func testSettingsMenuModelBuildsStableOptionTitles() {
        XCTAssertEqual(
            PomodoroSettingsMenuModel.focusOptions().map(\.title),
            ["15 minutes", "25 minutes", "30 minutes", "45 minutes", "60 minutes", "90 minutes"]
        )
        XCTAssertEqual(
            PomodoroSettingsMenuModel.breakOptions().map(\.title),
            ["30 seconds", "45 seconds", "1 minute", "3 minutes", "5 minutes", "10 minutes", "15 minutes"]
        )
        XCTAssertEqual(
            PomodoroSettingsMenuModel.cycleOptions().map(\.title),
            ["1 cycle", "2 cycles", "3 cycles", "4 cycles", "5 cycles", "6 cycles", "7 cycles", "8 cycles", "9 cycles", "10 cycles"]
        )
    }

    func testSettingsMenuModelFormatsSelectedValues() {
        XCTAssertEqual(PomodoroSettingsMenuModel.focusValue(25), "25 minutes (Default)")
        XCTAssertEqual(PomodoroSettingsMenuModel.focusValue(45), "45 minutes")
        XCTAssertEqual(PomodoroSettingsMenuModel.breakValue(300), "5 minutes")
        XCTAssertEqual(PomodoroSettingsMenuModel.cycleValue(1), "1 cycle")
        XCTAssertEqual(PomodoroSettingsMenuModel.cycleValue(10), "10 cycles")
    }

    func testPomodoroClockDigitsParsesTwoDigitGroups() {
        let digits = PomodoroClockDigits.from("25:00")

        XCTAssertEqual(digits.minutes, Array("25"))
        XCTAssertEqual(digits.seconds, Array("00"))
        XCTAssertEqual(digits.digits, Array("2500"))
    }

    func testPomodoroClockDigitsPadsSingleDigitMinutes() {
        let digits = PomodoroClockDigits.from("9:59")

        XCTAssertEqual(digits.minutes, Array("09"))
        XCTAssertEqual(digits.seconds, Array("59"))
    }

    func testSlidingTimerDiffMarksOnlyChangedNumericSlots() {
        XCTAssertEqual(
            SlidingTimerDiff.changedDigitIndices(previous: "25:00", current: "24:59"),
            [1, 2, 3]
        )
    }

    func testSlidingTimerDiffHandlesMultipleSecondDigits() {
        XCTAssertEqual(
            SlidingTimerDiff.changedDigitIndices(previous: "25:10", current: "25:09"),
            [2, 3]
        )
    }

    func testSlidingTimerDiffSkipsIdenticalValues() {
        XCTAssertEqual(
            SlidingTimerDiff.changedDigitIndices(previous: "25:00", current: "25:00"),
            []
        )
    }

    func testSlidingTimerDiffMarksVisibleSlotsForMalformedValues() {
        XCTAssertEqual(
            SlidingTimerDiff.changedDigitIndices(previous: "bad", current: "10:00"),
            [0, 1, 2, 3]
        )
    }

    func testPomodoroCompactTimeFormatter() {
        XCTAssertEqual(PomodoroCompactTimeFormatter.remaining((35 * 60) + 37), "35m37s")
        XCTAssertEqual(PomodoroCompactTimeFormatter.remaining((4 * 60) + 37), "4m37s")
        XCTAssertEqual(PomodoroCompactTimeFormatter.remaining(25 * 60), "25m")
        XCTAssertEqual(PomodoroCompactTimeFormatter.remaining(0), "0s")
        XCTAssertEqual(PomodoroCompactTimeFormatter.clock("35:37"), "35m37s")
        XCTAssertEqual(PomodoroCompactTimeFormatter.clock("04:37"), "4m37s")
        XCTAssertEqual(PomodoroCompactTimeFormatter.clock("25:00"), "25m")
    }

    func testPomodoroCompactIconModelUsesCoffeeForBreakOnly() {
        XCTAssertEqual(PomodoroCompactIconModel.icon(for: .idle), .timer)
        XCTAssertEqual(PomodoroCompactIconModel.icon(for: .focus), .timer)
        XCTAssertEqual(PomodoroCompactIconModel.icon(for: .paused), .timer)
        XCTAssertEqual(PomodoroCompactIconModel.icon(for: .breakReady), .timer)
        XCTAssertEqual(PomodoroCompactIconModel.icon(for: .nextFocusReady), .timer)
        XCTAssertEqual(PomodoroCompactIconModel.icon(for: .completed), .timer)
        XCTAssertEqual(PomodoroCompactIconModel.icon(for: .breakPhase), .coffee)
    }

    func testPomodoroCompactPriorityPhases() {
        XCTAssertFalse(PomodoroPhase.idle.hasCompactPriority)
        XCTAssertTrue(PomodoroPhase.focus.hasCompactPriority)
        XCTAssertTrue(PomodoroPhase.breakPhase.hasCompactPriority)
        XCTAssertTrue(PomodoroPhase.paused.hasCompactPriority)
        XCTAssertTrue(PomodoroPhase.breakReady.hasCompactPriority)
        XCTAssertTrue(PomodoroPhase.nextFocusReady.hasCompactPriority)
        XCTAssertFalse(PomodoroPhase.completed.hasCompactPriority)
    }

    private func date(hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        Date.make(
            year: 2026,
            month: 4,
            day: 22,
            hour: hour,
            minute: minute,
            second: second,
            calendar: calendar
        )
    }
}
