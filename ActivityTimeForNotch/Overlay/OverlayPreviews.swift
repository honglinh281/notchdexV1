import SwiftUI

#Preview("Activity Time") {
    OverlayRootView(viewModel: .preview())
}

#Preview("Pomodoro Idle") {
    PomodoroView(
        controller: PomodoroController(
            store: MemoryPomodoroStore(),
            notifier: NullPomodoroNotifier(),
            now: Date.make(year: 2026, month: 4, day: 22, hour: 9)
        ),
        onCancel: {}
    )
    .background(.black)
}

#Preview("Media Default") {
    MediaView(controller: .preview())
        .background(.black)
}

#Preview("Media Lyrics") {
    MediaView(controller: {
        let controller = MediaController.preview()
        controller.toggleLyrics()
        return controller
    }())
        .background(.black)
}

#Preview("Pomodoro Focus") {
    PomodoroView(
        controller: PomodoroController(
            store: MemoryPomodoroStore(
                state: PomodoroState(
                    session: PomodoroSession(
                        phase: .focus,
                        cycleIndex: 1,
                        phaseEndsAt: Date.make(year: 2026, month: 4, day: 22, hour: 9, minute: 18)
                    )
                )
            ),
            notifier: NullPomodoroNotifier(),
            now: Date.make(year: 2026, month: 4, day: 22, hour: 9, minute: 5)
        ),
        onCancel: {}
    )
    .background(.black)
}

#Preview("Pomodoro Paused") {
    PomodoroView(
        controller: PomodoroController(
            store: MemoryPomodoroStore(
                state: PomodoroState(
                    session: PomodoroSession(
                        phase: .paused,
                        cycleIndex: 1,
                        pausedPhase: .focus,
                        pausedRemainingTime: 12 * 60
                    )
                )
            ),
            notifier: NullPomodoroNotifier(),
            now: Date.make(year: 2026, month: 4, day: 22, hour: 9)
        ),
        onCancel: {}
    )
    .background(.black)
}

#Preview("Pomodoro Break Ready") {
    PomodoroView(
        controller: PomodoroController(
            store: MemoryPomodoroStore(
                state: PomodoroState(session: PomodoroSession(phase: .breakReady, cycleIndex: 1))
            ),
            notifier: NullPomodoroNotifier(),
            now: Date.make(year: 2026, month: 4, day: 22, hour: 9)
        ),
        onCancel: {}
    )
    .background(.black)
}

#Preview("Pomodoro Complete") {
    PomodoroView(
        controller: PomodoroController(
            store: MemoryPomodoroStore(
                state: PomodoroState(session: PomodoroSession(phase: .completed, cycleIndex: 1))
            ),
            notifier: NullPomodoroNotifier(),
            now: Date.make(year: 2026, month: 4, day: 22, hour: 9)
        ),
        onCancel: {}
    )
    .background(.black)
}
