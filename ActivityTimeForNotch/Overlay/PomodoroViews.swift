import AppKit
import SwiftUI
import PhosphorSwift

private enum PomodoroMetrics {
    static let contentTop: CGFloat = 38
    static let contentWidth: CGFloat = 320
    static let mainGap = NotchTokens.Gap.px20
    static let headerGap = NotchTokens.Gap.px6
    static let headerActionGap = NotchTokens.Gap.px12
    static let timerControlWidth: CGFloat = 268
    static let timerControlHeight: CGFloat = 58
    static let stepButtonWidth = NotchTokens.Size.px32
    static let stepButtonHeight = NotchTokens.Size.px24
    static let stepIconSize = NotchTokens.IconSize.px16
    static let actionGroupWidth: CGFloat = 252
    static let actionButtonWidth: CGFloat = 123
    static let actionButtonHeight = NotchTokens.Size.px36
    static let settingsWidth: CGFloat = 320
    static let settingsHeight: CGFloat = 192
    static let settingsRowHeight: CGFloat = 45
    static let settingsDividerWidth: CGFloat = 292
    static let settingsDividerContainerHeight = NotchTokens.Size.px4
    static let timerTextWidth: CGFloat = 132
    static let timerTextHeight: CGFloat = 58
    static let timerDigitWidth: CGFloat = 28
    static let timerSeparatorWidth: CGFloat = 12
}

struct PomodoroView: View {
    @ObservedObject var controller: PomodoroController
    var onCancel: () -> Void
    var onMenuVisibilityChange: (Bool) -> Void = { _ in }

    var body: some View {
        VStack(spacing: PomodoroMetrics.mainGap) {
            VStack(spacing: PomodoroMetrics.headerActionGap) {
                VStack(spacing: PomodoroMetrics.headerGap) {
                    Ph.timer.fill
                        .color(NotchTokens.Icon.icon100)
                        .frame(width: NotchTokens.IconSize.px22, height: NotchTokens.IconSize.px22)
                        .frame(width: NotchTokens.Size.px28, height: NotchTokens.Size.px28)

                    Text(controller.snapshot.label)
                        .pomodoroText(size: 15, color: NotchTokens.Content.content48)
                        .frame(width: PomodoroMetrics.contentWidth, height: NotchTokens.Size.px18)

                    PomodoroTimerControl(controller: controller)
                        .frame(
                            width: PomodoroMetrics.timerControlWidth,
                            height: PomodoroMetrics.timerControlHeight
                        )
                }
                .frame(width: PomodoroMetrics.contentWidth)

                PomodoroActionButtons(
                    snapshot: controller.snapshot,
                    onCancel: onCancel,
                    onPrimary: controller.primaryAction
                )
            }

            PomodoroSettingsCard(
                controller: controller,
                onMenuVisibilityChange: onMenuVisibilityChange
            )

            Spacer(minLength: 0)
        }
        .padding(.top, PomodoroMetrics.contentTop)
        .frame(width: PanelMetrics.panelSize.width, height: PanelMetrics.panelSize.height, alignment: .top)
        .background(NotchTokens.Surface.background)
    }
}

private struct PomodoroTimerControl: View {
    @ObservedObject var controller: PomodoroController

    var body: some View {
        HStack(spacing: NotchTokens.Gap.px20) {
            PomodoroStepButton(systemName: "minus", isDisabled: canDecreaseFocus == false) {
                controller.stepFocusMinutes(-1)
            }

            SlidingTimerText(value: controller.snapshot.formattedTime)
                .frame(width: PomodoroMetrics.timerTextWidth, height: PomodoroMetrics.timerTextHeight)

            PomodoroStepButton(systemName: "plus", isDisabled: canIncreaseFocus == false) {
                controller.stepFocusMinutes(1)
            }
        }
    }

    private var canDecreaseFocus: Bool {
        controller.snapshot.isSettingsEditable &&
            controller.snapshot.settings.focusMinutes > PomodoroSettings.focusMinuteRange.lowerBound
    }

    private var canIncreaseFocus: Bool {
        controller.snapshot.isSettingsEditable &&
            controller.snapshot.settings.focusMinutes < PomodoroSettings.focusMinuteRange.upperBound
    }
}

private struct SlidingTimerText: View {
    let value: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previousValue: String
    @State private var slots: [SlidingTimerSlot]
    @State private var generation = 0

    init(value: String) {
        self.value = value
        _previousValue = State(initialValue: value)
        _slots = State(initialValue: Self.initialSlots(for: value))
    }

    var body: some View {
        HStack(spacing: NotchTokens.Gap.px4) {
            HStack(spacing: 0) {
                SlidingTimerDigit(slot: slots[0])
                SlidingTimerDigit(slot: slots[1])
            }

            Text(":")
                .timerGlyph(width: PomodoroMetrics.timerSeparatorWidth)
                .padding(.bottom, NotchTokens.Gap.px8)

            HStack(spacing: 0) {
                SlidingTimerDigit(slot: slots[2])
                SlidingTimerDigit(slot: slots[3])
            }
        }
        .frame(width: PomodoroMetrics.timerTextWidth, height: PomodoroMetrics.timerTextHeight)
        .clipped()
        .onChange(of: value) { _, newValue in
            let changedIndices = SlidingTimerDiff.changedDigitIndices(
                previous: previousValue,
                current: newValue
            )
            let nextDigits = PomodoroClockDigits.from(newValue).digits

            guard changedIndices.isEmpty == false else {
                previousValue = newValue
                return
            }

            if reduceMotion {
                previousValue = newValue
                slots = Self.initialSlots(for: newValue)
                return
            }

            generation += 1
            let currentGeneration = generation
            self.previousValue = newValue

            for index in changedIndices {
                guard slots.indices.contains(index), nextDigits.indices.contains(index) else {
                    continue
                }

                let delay = Self.delay(for: index, changedIndices: changedIndices)
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    guard generation == currentGeneration,
                          slots.indices.contains(index),
                          nextDigits.indices.contains(index) else {
                        return
                    }

                    withAnimation(.timingCurve(0.25, 0.78, 0.28, 1, duration: 0.32)) {
                        slots[index].character = nextDigits[index]
                        slots[index].identity += 1
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value)
    }

    private static func initialSlots(for value: String) -> [SlidingTimerSlot] {
        PomodoroClockDigits.from(value).digits.enumerated().map { index, character in
            SlidingTimerSlot(
                id: index,
                character: character,
                identity: 0
            )
        }
    }

    private static func delay(for index: Int, changedIndices: [Int]) -> TimeInterval {
        let isOnesDigit = index == 1 || index == 3
        let previousInGroup = index - 1
        return isOnesDigit && changedIndices.contains(previousInGroup) ? 0.035 : 0
    }
}

private struct SlidingTimerDigit: View {
    let slot: SlidingTimerSlot

    var body: some View {
        ZStack {
            Text(String(slot.character))
                .timerGlyph(width: PomodoroMetrics.timerDigitWidth)
                .id(slot.identity)
                .transition(
                    AnyTransition.asymmetric(
                        insertion: AnyTransition.move(edge: Edge.bottom),
                        removal: AnyTransition.move(edge: Edge.top)
                    )
                )
        }
        .frame(width: PomodoroMetrics.timerDigitWidth, height: PomodoroMetrics.timerTextHeight)
        .clipped()
    }
}

private struct SlidingTimerSlot: Identifiable, Equatable {
    let id: Int
    var character: Character
    var identity: Int
}

private struct PomodoroStepButton: View {
    let systemName: String
    let isDisabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(NotchTokens.Icon.icon100)
                .frame(width: PomodoroMetrics.stepIconSize, height: PomodoroMetrics.stepIconSize)
                .frame(width: PomodoroMetrics.stepButtonWidth, height: PomodoroMetrics.stepButtonHeight)
                .background(NotchTokens.Surface.surface12)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? NotchTokens.Opacity.opacity40 : NotchTokens.Opacity.opacity100)
    }
}

private struct PomodoroActionButtons: View {
    let snapshot: PomodoroSnapshot
    var onCancel: () -> Void
    var onPrimary: () -> Void

    var body: some View {
        HStack(spacing: NotchTokens.Gap.px6) {
            Button(action: onCancel) {
                Text("Cancel")
                    .pomodoroText(size: 15, color: cancelTextColor)
                    .frame(width: PomodoroMetrics.actionButtonWidth, height: PomodoroMetrics.actionButtonHeight)
                    .background(NotchTokens.Surface.surface12)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button(action: onPrimary) {
                Text(snapshot.primaryButtonTitle)
                    .pomodoroText(size: 15, color: primaryTextColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(width: PomodoroMetrics.actionButtonWidth, height: PomodoroMetrics.actionButtonHeight)
                    .background(primaryFill)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(width: PomodoroMetrics.actionGroupWidth, height: PomodoroMetrics.actionButtonHeight)
    }

    private var primaryFill: Color {
        switch snapshot.phase {
        case .focus, .breakPhase:
            return NotchTokens.Surface.surfaceWarning
        default:
            return NotchTokens.Surface.surfaceSuccess
        }
    }

    private var primaryTextColor: Color {
        switch snapshot.phase {
        case .focus, .breakPhase:
            return NotchTokens.Content.contentWarning
        default:
            return NotchTokens.Content.contentSuccess
        }
    }

    private var cancelTextColor: Color {
        switch snapshot.phase {
        case .focus, .breakPhase, .paused, .breakReady, .nextFocusReady:
            return NotchTokens.Content.content100
        default:
            return NotchTokens.Content.content32
        }
    }
}

private struct PomodoroSettingsCard: View {
    @ObservedObject var controller: PomodoroController
    var onMenuVisibilityChange: (Bool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            PomodoroSettingsMenuRow(
                title: "Focus duration",
                value: focusValue,
                options: focusOptions,
                isEditable: controller.snapshot.isSettingsEditable,
                onMenuVisibilityChange: onMenuVisibilityChange
            ) { minutes in
                controller.setFocusMinutes(minutes)
            }

            PomodoroSettingsDivider()

            PomodoroSettingsMenuRow(
                title: "Break duration",
                value: breakValue,
                options: breakOptions,
                isEditable: controller.snapshot.isSettingsEditable,
                onMenuVisibilityChange: onMenuVisibilityChange
            ) { seconds in
                controller.setBreakSeconds(seconds)
            }

            PomodoroSettingsDivider()

            PomodoroSettingsMenuRow(
                title: "Number of cycles",
                value: cycleValue,
                options: cycleOptions,
                isEditable: controller.snapshot.isSettingsEditable,
                onMenuVisibilityChange: onMenuVisibilityChange
            ) { cycles in
                controller.setCycles(cycles)
            }

            PomodoroSettingsDivider()

            PomodoroToggleRow(
                title: "Auto start break after focus",
                isOn: controller.snapshot.settings.autoStartBreak,
                isEditable: controller.snapshot.isSettingsEditable
            ) {
                controller.setAutoStartBreak(controller.snapshot.settings.autoStartBreak == false)
            }
        }
        .frame(width: PomodoroMetrics.settingsWidth, height: PomodoroMetrics.settingsHeight)
        .background(NotchTokens.Surface.surface8)
        .clipShape(RoundedRectangle(cornerRadius: NotchTokens.Radius.px12, style: .continuous))
    }

    private var focusValue: String {
        PomodoroSettingsMenuModel.focusValue(controller.snapshot.settings.focusMinutes)
    }

    private var breakValue: String {
        PomodoroSettingsMenuModel.breakValue(controller.snapshot.settings.breakSeconds)
    }

    private var cycleValue: String {
        PomodoroSettingsMenuModel.cycleValue(controller.snapshot.settings.cycles)
    }

    private var focusOptions: [PomodoroSettingsOption] {
        PomodoroSettingsMenuModel.focusOptions()
    }

    private var breakOptions: [PomodoroSettingsOption] {
        PomodoroSettingsMenuModel.breakOptions()
    }

    private var cycleOptions: [PomodoroSettingsOption] {
        PomodoroSettingsMenuModel.cycleOptions()
    }
}

private struct PomodoroSettingsMenuRow: View {
    let title: String
    let value: String
    let options: [PomodoroSettingsOption]
    let isEditable: Bool
    var onMenuVisibilityChange: (Bool) -> Void
    var select: (Int) -> Void

    var body: some View {
        ZStack {
            rowLabel

            if isEditable {
                PomodoroSettingsMenuHitTarget(
                    options: options,
                    onMenuVisibilityChange: onMenuVisibilityChange,
                    select: select
                )
                .frame(width: PomodoroMetrics.settingsWidth, height: PomodoroMetrics.settingsRowHeight)
            }
        }
        .frame(width: PomodoroMetrics.settingsWidth, height: PomodoroMetrics.settingsRowHeight)
    }

    private var rowLabel: some View {
        HStack(spacing: NotchTokens.Gap.px5) {
            Text(title)
                .pomodoroText(size: 15, color: NotchTokens.Content.content100)
                .lineLimit(1)

            Spacer(minLength: NotchTokens.Gap.px8)

            Text(value)
                .pomodoroText(size: 15, color: NotchTokens.Content.content100)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(NotchTokens.Icon.icon80)
                .frame(width: NotchTokens.IconSize.px24, height: NotchTokens.IconSize.px14)
                .frame(width: 26, height: NotchTokens.Size.px18)
                .background(NotchTokens.Surface.surface12)
                .clipShape(RoundedRectangle(cornerRadius: NotchTokens.Radius.px6, style: .continuous))
        }
        .padding(.horizontal, NotchTokens.Gap.px16)
        .frame(width: PomodoroMetrics.settingsWidth, height: PomodoroMetrics.settingsRowHeight)
        .contentShape(Rectangle())
    }
}

private struct PomodoroSettingsMenuHitTarget: NSViewRepresentable {
    let options: [PomodoroSettingsOption]
    var onMenuVisibilityChange: (Bool) -> Void
    var select: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onMenuVisibilityChange: onMenuVisibilityChange,
            select: select
        )
    }

    func makeNSView(context: Context) -> MenuHitTargetView {
        let view = MenuHitTargetView()
        view.coordinator = context.coordinator
        return view
    }

    func updateNSView(_ nsView: MenuHitTargetView, context: Context) {
        context.coordinator.onMenuVisibilityChange = onMenuVisibilityChange
        context.coordinator.select = select
        nsView.options = options
        nsView.coordinator = context.coordinator
    }

    final class Coordinator: NSObject {
        var onMenuVisibilityChange: (Bool) -> Void
        var select: (Int) -> Void

        init(
            onMenuVisibilityChange: @escaping (Bool) -> Void,
            select: @escaping (Int) -> Void
        ) {
            self.onMenuVisibilityChange = onMenuVisibilityChange
            self.select = select
        }

        func setMenuVisible(_ isVisible: Bool) {
            onMenuVisibilityChange(isVisible)
        }

        @objc func selectOption(_ sender: NSMenuItem) {
            select(sender.tag)
        }
    }

    final class MenuHitTargetView: NSView {
        var options: [PomodoroSettingsOption] = []
        weak var coordinator: Coordinator?

        override var acceptsFirstResponder: Bool {
            true
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            true
        }

        override func mouseDown(with event: NSEvent) {
            showMenu()
        }

        private func showMenu() {
            guard let coordinator, options.isEmpty == false else {
                return
            }

            let menu = NSMenu()
            menu.autoenablesItems = false

            for option in options {
                let item = NSMenuItem(
                    title: option.title,
                    action: #selector(Coordinator.selectOption(_:)),
                    keyEquivalent: ""
                )
                item.target = coordinator
                item.tag = option.value
                menu.addItem(item)
            }

            coordinator.setMenuVisible(true)
            defer {
                coordinator.setMenuVisible(false)
            }
            menu.popUp(positioning: nil, at: menuOrigin(for: menu), in: self)
        }

        private func menuOrigin(for menu: NSMenu) -> NSPoint {
            let rowRightPadding: CGFloat = 16
            let minimumMenuWidth: CGFloat = 116
            let estimatedMenuWidth = max(
                minimumMenuWidth,
                estimatedWidth(for: menu) + 48
            )
            let leadingX = max(
                bounds.minX + rowRightPadding,
                bounds.maxX - rowRightPadding - estimatedMenuWidth
            )

            return NSPoint(x: leadingX, y: bounds.minY)
        }

        private func estimatedWidth(for menu: NSMenu) -> CGFloat {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.menuFont(ofSize: 0)
            ]

            return menu.items
                .map { ($0.title as NSString).size(withAttributes: attributes).width }
                .max() ?? 0
        }
    }
}

private struct PomodoroToggleRow: View {
    let title: String
    let isOn: Bool
    let isEditable: Bool
    var action: () -> Void

    var body: some View {
        Button {
            guard isEditable else {
                return
            }
            action()
        } label: {
            HStack(spacing: NotchTokens.Gap.px8) {
                Text(title)
                    .pomodoroText(size: 15, color: NotchTokens.Content.content100)
                    .lineLimit(1)

                Spacer(minLength: NotchTokens.Gap.px8)

                PomodoroToggleSwitch(isOn: isOn)
            }
            .padding(.horizontal, NotchTokens.Gap.px16)
            .frame(width: PomodoroMetrics.settingsWidth, height: PomodoroMetrics.settingsRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PresslessButtonStyle())
    }
}

private struct PresslessButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

private struct PomodoroToggleSwitch: View {
    let isOn: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(trackFill)
                .frame(width: 51, height: 27)

            Circle()
                .fill(NotchTokens.Icon.icon100)
                .frame(width: 23, height: 23)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                .shadow(color: .black.opacity(0.06), radius: 1, y: 3)
                .offset(x: isOn ? 26 : 2)
        }
        .frame(width: 51, height: 27)
        .animation(.spring(response: 0.24, dampingFraction: 0.84), value: isOn)
    }

    private var trackFill: Color {
        isOn ? NotchTokens.Content.contentSuccess : NotchTokens.Surface.surface12
    }
}

private struct PomodoroSettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(NotchTokens.Border.border8)
            .frame(width: PomodoroMetrics.settingsDividerWidth, height: NotchTokens.Stroke.px1)
            .frame(width: PomodoroMetrics.settingsWidth, height: PomodoroMetrics.settingsDividerContainerHeight)
    }
}

private extension Text {
    func pomodoroText(size: CGFloat, color: Color) -> some View {
        self
            .font(.system(size: size, weight: .regular))
            .tracking(-0.15)
            .foregroundStyle(color)
    }

    func timerGlyph(width: CGFloat) -> some View {
        self
            .font(.system(size: 48, weight: .regular))
            .monospacedDigit()
            .tracking(-0.48)
            .foregroundStyle(NotchTokens.Content.content100)
            .frame(width: width, height: PomodoroMetrics.timerTextHeight)
    }
}
