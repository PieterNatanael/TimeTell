//
//  ContentView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 07/03/24.
//
//  The TimeTell tab: a little device that tells the time out loud. The
//  Mode cap picks what it tells: how long it has been (Stopwatch), how
//  long is left (Countdown) or what time it is (Clock).
//

import SwiftUI
import StoreKit

struct ContentView: View {

    @ObservedObject private var timerManager = TimerManager.shared
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @CurrentClockFace private var clockFace
    @CurrentDisplayStyle private var displayStyle

    @AppStorage(AutoStop.storageKey) private var autoStop: AutoStop = AutoStop.defaultChoice
    @AppStorage(ScreenAwake.storageKey) private var keepScreenOn = true

    @State private var ringProgress: Double = 0
    /// The countdown's Time wheel (0…1). It rolls freely; the length follows it.
    @State private var timeWheel = 0.0
    @State private var showSupport = false
    @State private var showTipLine = false
    @Environment(\.requestReview) private var requestReview

    private var mode: TimeTellMode { timerManager.mode }
    private var isActive: Bool { timerManager.isActive }
    /// A clock can't be paused: Stop ends it.
    private var canPause: Bool { isActive && mode != .clock }
    private var uses24Hour: Bool { TimerManager.phoneUses24HourClock }

    // MARK: - Body

    var body: some View {
        let m = theme.material
        DeviceScreen {
            ScreenHeader(title: "Time Tell")
        } top: { compact in
            topRow(m, compact: compact).frame(height: compact ? 96 : 112)
        } display: {
            display(m)
        } bottom: { compact in
            bottomRow(m, compact: compact).frame(height: compact ? 110 : 132)
        }
        .background(theme.backgroundGradient.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: isActive)
        .animation(.easeInOut(duration: 0.2), value: mode)
        .sheet(isPresented: $showSupport, onDismiss: { showTipLine = false }) {
            SupportView()
                .environmentObject(subscriptionManager)
        }
        .onAppear {
            syncWheel()
            updateRing()
        }
        // The timer keeps running (and talking) while another tab is open.
        .onDisappear {
            showTipLine = false
        }
        // Keep the ring in sync every second.
        .onChange(of: timerManager.elapsed) { _ in updateRing() }
        .onChange(of: timerManager.isTimerRunning) { _ in updateRing() }
        .onChange(of: mode) { _ in
            showTipLine = false
            syncWheel()
            updateRing()
        }
        .onChange(of: timeWheel) { value in
            let steps = TimerManager.countdownSteps
            let index = Int((value * Double(steps.count - 1)).rounded())
            // Leave the length alone until the wheel really moves a step.
            if index != Self.stepIndex(for: timerManager.countdownSeconds) {
                timerManager.countdownSeconds = steps[index]
            }
        }
        // A length set elsewhere (Siri, Shortcuts) turns the wheel to match.
        .onChange(of: timerManager.countdownSeconds) { seconds in
            let steps = TimerManager.countdownSteps
            if Int((timeWheel * Double(steps.count - 1)).rounded()) != Self.stepIndex(for: seconds) { syncWheel() }
            updateRing()
        }
        // A countdown that ran out is a finished session too.
        .onChange(of: timerManager.timeIsUp) { up in
            if up { sessionEnded(seconds: timerManager.elapsed) }
        }
        .onChange(of: keepScreenOn) { _ in ScreenAwake.update() }
    }

    // MARK: - Top row: mode, interval, keep screen on

    private func topRow(_ m: DeviceMaterial, compact: Bool) -> some View {
        // A little tighter than the other rows: four choices need the room.
        HStack(spacing: 10) {
            Button(action: nextMode) {
                VStack(spacing: 3) {
                    Image(systemName: mode.symbol)
                        .font(.system(size: 20, weight: .bold))
                    Text("MODE")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(0.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(width: 58, height: 58)
            }
            .buttonStyle(.tactileRound(face: m.button, glyph: m.glyph))
            .frame(width: 72)
            .disabled(isActive)
            .opacity(isActive ? 0.45 : 1)
            .accessibilityLabel("Mode")
            .accessibilityValue(mode.name)
            .accessibilityHint("Changes what TimeTell tells: time passed, time left or the time of day")

            VStack(spacing: 8) {
                EngravedText(String(localized: "Speak every"), size: 10, on: m.well)
                SlideSelector(selection: intervalIndex,
                              titles: mode.intervalChoices.map(TimerManager.shortIntervalLabel),
                              spokenTitles: mode.intervalChoices.map { TimerManager.spokenPhrase(for: $0) ?? "" },
                              material: m, height: compact ? 44 : 54, fontSize: compact ? 14 : 16,
                              accessibilityLabel: String(localized: "Speak every"))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 10)
            .tactileWell(m.well)

            RockerSwitch(isOn: $keepScreenOn, symbol: "sun.max.fill", material: m,
                         accessibilityLabel: String(localized: "Keep screen on"))
                .padding(6)
                .tactileWell(m.well, radius: 36)
                .frame(width: compact ? 62 : 72)
                .frame(width: 72)
        }
    }

    /// The interval slider position, written straight to the timer.
    private var intervalIndex: Binding<Int> {
        Binding(
            get: { mode.intervalChoices.firstIndex(of: timerManager.announceEvery) ?? 1 },
            set: { index in
                timerManager.announceEvery = mode.intervalChoices[index]
                updateRing()
            }
        )
    }

    private func nextMode() {
        let all = TimeTellMode.allCases
        let i = all.firstIndex(of: mode) ?? 0
        timerManager.setMode(all[(i + 1) % all.count])
    }

    // MARK: - Display

    private func display(_ m: DeviceMaterial) -> some View {
        GeometryReader { space in
            clock(size: max(150, min(270, space.size.width - 40, space.size.height - 84)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .top) {
            HStack {
                DisplayPill(text: stateText, light: stateLight)
                Spacer()
                modePill
            }
            .padding(10)
        }
        .overlay(alignment: .bottom) {
            ZStack {
                // After a good session, a gentle tip line (never a pop-up).
                if showTipLine && !isActive {
                    TipLine { showSupport = true }
                } else {
                    HStack {
                        endPill
                        Spacer()
                        DisplayPill(text: keepScreenOn ? String(localized: "Screen stays on") : String(localized: "Screen may lock"))
                    }
                }
            }
            .padding(10)
        }
        .deviceDisplay(m)
    }

    private var stateText: String {
        if timerManager.isPaused { return String(localized: "Paused") }
        if timerManager.isTimerRunning { return String(localized: "Telling") }
        if timerManager.timeIsUp { return String(localized: "Done") }
        return String(localized: "Ready")
    }

    private var stateLight: DisplayPill.Light {
        if timerManager.isPaused { return .paused }
        return timerManager.isTimerRunning ? .on : .idle
    }

    /// Top right: the mode, with AM or PM on a 12-hour clock.
    @ViewBuilder
    private var modePill: some View {
        if mode == .clock && !uses24Hour {
            TimelineView(.everyMinute) { context in
                DisplayPill(text: "\(mode.name) · \(TimerManager.clockPeriod(for: context.date, uses24Hour: false))")
            }
        } else {
            DisplayPill(text: mode.name)
        }
    }

    /// Bottom left: when the session ends. A countdown ends at its own
    /// time ("Ends 8:15"), the others at the auto-stop time.
    @ViewBuilder
    private var endPill: some View {
        if mode == .countdown {
            if !timerManager.timeIsUp {
                TimelineView(.everyMinute) { context in
                    let end = context.date.addingTimeInterval(TimeInterval(timerManager.remaining))
                    DisplayPill(text: String(localized: "Ends \(TimerManager.clockLabel(for: end))"))
                }
            }
        } else {
            DisplayPill(text: autoStop == .off ? String(localized: "No auto-stop") : String(localized: "Auto-stop \(autoStop.shortName)"))
        }
    }

    /// The clock face for the mode. Tap it to pause or resume; in Clock
    /// mode a tap says the time. A long press says the time in any mode.
    private func clock(size: CGFloat) -> some View {
        Group {
            if mode == .clock {
                // A clock shows the time whether or not it is telling it.
                TimelineView(.periodic(from: Self.wholeSecond, by: 1)) { context in
                    face(size: size, time: TimerManager.clockDisplay(for: context.date, uses24Hour: uses24Hour))
                        .onChange(of: context.date) { updateRing(at: $0) }
                }
            } else {
                face(size: size, time: TimerManager.displayString(for: mode == .countdown ? timerManager.remaining
                                                                                         : timerManager.elapsed))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTime)
        .contentShape(Circle())
        .onTapGesture(perform: clockTapped)
        .onLongPressGesture(minimumDuration: 0.45, perform: sayNow)
        .accessibilityAddTraits(canPause || mode == .clock ? .isButton : [])
        .accessibilityHint(clockHint)
        .accessibilityAction(.default, clockTapped)
        .accessibilityAction(named: Text("Say the time"), sayNow)
    }

    private static let wholeSecond = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))

    private func face(size: CGFloat, time: String) -> some View {
        ClockFaceView(
            face: clockFace,
            progress: ringProgress,
            time: time,
            caption: caption,
            size: size,
            dimmed: timerManager.isPaused,
            style: displayStyle
        )
    }

    private func clockTapped() {
        if mode == .clock {
            sayNow()
        } else if isActive {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            pauseOrResume()
        }
    }

    private func sayNow() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        timerManager.sayNow()
    }

    private var clockHint: String {
        if mode == .clock { return String(localized: "Says the time") }
        guard isActive else { return "" }
        return timerManager.isPaused ? String(localized: "Resumes the session") : String(localized: "Pauses the session")
    }

    private var caption: String {
        if timerManager.isPaused { return String(localized: "Paused · tap to resume") }
        if timerManager.timeIsUp { return TimerManager.timeIsUpPhrase }
        if timerManager.stoppedAutomatically && !isActive {
            return AutoStop.stoppedPhrase(after: timerManager.elapsed)
        }
        if !isActive {
            if mode == .countdown { return String(localized: "set with the Time wheel") }
            if mode == .clock { return String(localized: "tap to hear the time") }
        }
        return String(localized: "speaks every \(TimerManager.intervalLabel(timerManager.announceEvery))")
    }

    // MARK: - Bottom row: pause, start, auto-stop or the Time wheel

    private func bottomRow(_ m: DeviceMaterial, compact: Bool) -> some View {
        HStack(spacing: 14) {
            PauseCap(isActive: canPause, isPaused: timerManager.isPaused, action: pauseOrResume)
                .frame(width: 72)

            StartStopButton(isActive: isActive, size: compact ? 96 : 118, action: startOrStop)
                .frame(maxWidth: .infinity)

            if mode == .countdown {
                // A countdown ends by itself, so the auto-stop key makes
                // way for the wheel that sets its length.
                VStack(spacing: 6) {
                    EngravedText(String(localized: "Time"), size: 9, on: m.well)
                    ThumbWheel(value: $timeWheel, axis: .vertical, color: m.wheel,
                               pointsPerUnit: CGFloat(TimerManager.countdownSteps.count) * 12,
                               accessibilityLabel: String(localized: "Countdown time"),
                               accessibilityValue: TimerManager.spokenPhrase(for: timerManager.countdownSeconds) ?? "",
                               accessibilityStep: 1 / Double(TimerManager.countdownSteps.count - 1))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .tactileWell(m.well)
                .frame(width: 72)
                .disabled(isActive)
                .transition(.opacity)
            } else {
                Button(action: nextAutoStop) {
                    VStack(spacing: 2) {
                        Text(autoStop == .off ? "∞" : autoStop.shortName)
                            .font(.system(size: 19, weight: .bold, design: .rounded).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("STOP")
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .tracking(1)
                            .opacity(0.6)
                    }
                    .frame(width: 58, height: 58)
                }
                .buttonStyle(.tactileKey(face: m.key, glyph: .white))
                .frame(width: 72)
                .accessibilityLabel("Auto-stop")
                .accessibilityValue(autoStop.name)
                .accessibilityHint("Changes when a forgotten session stops by itself")
                .transition(.opacity)
            }
        }
    }

    private func nextAutoStop() {
        let all = AutoStop.allCases
        let i = all.firstIndex(of: autoStop) ?? 0
        autoStop = all[(i + 1) % all.count]
    }

    static func stepIndex(for seconds: Int) -> Int {
        let steps = TimerManager.countdownSteps
        return steps.indices.min { abs(steps[$0] - seconds) < abs(steps[$1] - seconds) } ?? 0
    }

    private func syncWheel() {
        timeWheel = Double(Self.stepIndex(for: timerManager.countdownSeconds)) / Double(TimerManager.countdownSteps.count - 1)
    }

    // MARK: - Actions

    private func startOrStop() {
        if isActive {
            stop()
        } else {
            showTipLine = false
            timerManager.resetTimer()   // clears a session that stopped by itself
            timerManager.startTimer()
        }
    }

    private func pauseOrResume() {
        guard mode != .clock else { return }
        if timerManager.isTimerRunning {
            timerManager.pauseTimer()
        } else if timerManager.isPaused {
            timerManager.startTimer()
        }
    }

    private func stop() {
        let sessionSeconds = timerManager.elapsed
        timerManager.resetTimer()
        sessionEnded(seconds: sessionSeconds)
    }

    private func sessionEnded(seconds: Int) {
        let moment = GoodMoments.afterSession(seconds: seconds)
        withAnimation {
            showTipLine = moment == .tipLine
        }
        if moment == .askForRating {
            // A moment after the session ends, never during one.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { requestReview() }
        }
    }

    /// What VoiceOver reads for the clock: the time as the voice would say it.
    private var accessibilityTime: String {
        let every = TimerManager.spokenPhrase(for: timerManager.announceEvery) ?? ""
        let time: String
        switch mode {
        case .stopwatch:
            time = TimerManager.spokenPhrase(for: timerManager.elapsed) ?? String(localized: "0 seconds")
        case .countdown:
            time = timerManager.timeIsUp ? TimerManager.timeIsUpPhrase
                : TimerManager.remainingPhrase(for: timerManager.remaining) ?? String(localized: "0 seconds")
        case .clock:
            time = timerManager.clockPhrase(for: Date())
        }
        return String(localized: "\(time), speaks every \(every)")
    }

    // MARK: - Helpers

    /// Where the ring stands (0 → 1): how far into the current speech cycle
    /// on the stopwatch and the clock, how much time is left on a countdown.
    private func progress(at date: Date) -> Double {
        switch mode {
        case .stopwatch:
            let every = timerManager.announceEvery
            return Double(timerManager.elapsed % every) / Double(every)
        case .countdown:
            let length = timerManager.remaining + (isActive || timerManager.timeIsUp ? timerManager.elapsed : 0)
            return length > 0 ? Double(timerManager.remaining) / Double(length) : 0
        case .clock:
            guard timerManager.isTimerRunning else { return 0 }
            return TimerManager.clockProgress(at: date, every: timerManager.announceEvery, timeZone: .autoupdatingCurrent)
        }
    }

    /// Disables animation when the ring starts over, so the arc snaps back
    /// cleanly instead of sweeping backwards.
    private func updateRing(at date: Date = Date()) {
        let newProgress = progress(at: date)
        guard newProgress != ringProgress else { return }
        if mode != .countdown && newProgress < ringProgress - 0.5 {
            // Arc reset — jump instantly, then re-enable animation on next tick
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { ringProgress = newProgress }
        } else {
            ringProgress = newProgress
        }
    }
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        MainAppView()
            .environmentObject(SubscriptionManager())
    }
}
