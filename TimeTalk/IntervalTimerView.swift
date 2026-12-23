//
//  IntervalTimerView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 16/04/25.
//

import SwiftUI
import StoreKit

struct IntervalTimerView: View {

    @ObservedObject private var manager = IntervalTimerManager.shared
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @CurrentClockFace private var clockFace
    @CurrentDisplayStyle private var displayStyle

    // Remembered, so the tab opens on the last interval used.
    @AppStorage("Chime.minutes") private var selectedMinutes = 0
    @AppStorage("Chime.seconds") private var selectedSeconds = 30
    /// 0 = no limit.
    @AppStorage("Chime.rounds") private var rounds = 0
    static let maxRounds = 99

    // Work & Rest mode, with its own remembered lengths.
    @AppStorage("Chime.workRest") private var workRest = false
    @AppStorage("Chime.work") private var workSeconds = 40
    @AppStorage("Chime.rest") private var restSeconds = 20
    /// Which part the wheels set in Work & Rest mode.
    @State private var editingRest = false

    @State private var showSupport = false
    @State private var showTipLine = false
    /// "12 chimes · 6:00", shown for a few seconds after a session.
    @State private var summary: ChimeSessionSummary?
    @Environment(\.requestReview) private var requestReview

    private let presets: [(label: String, minutes: Int, seconds: Int)] = [
        ("15s",  0, 15),
        ("30s",  0, 30),
        ("1 min", 1,  0),
        ("5 min", 5,  0),
        ("10 min",10,  0),
        ("25 min",25,  0),
    ]

    /// Work and rest seconds: short workouts, then focus blocks.
    private let workRestPresets: [(work: Int, rest: Int)] = [
        (20, 10), (30, 15), (40, 20),
        (45, 15), (60, 30), (25 * 60, 5 * 60),
    ]

    private var totalSeconds: Int { selectedMinutes * 60 + selectedSeconds }

    /// What Start will run.
    private var plan: ChimePlan {
        workRest ? ChimePlan(work: workSeconds, rest: restSeconds) : ChimePlan(work: totalSeconds)
    }

    private var planIsValid: Bool {
        plan.work >= IntervalTimerManager.minimumInterval
            && (!plan.isWorkRest || plan.rest >= IntervalTimerManager.minimumInterval)
    }
    private var isActive: Bool { manager.isRunning || manager.isPaused }

    // MARK: - Wheels

    /// Lengths the Time wheel steps through: fine steps for short
    /// intervals, coarser ones for focus blocks, up to an hour.
    static let durationSteps: [Int] = {
        var steps = Array(stride(from: 5, through: 60, by: 5))
        steps += stride(from: 75, through: 300, by: 15)
        steps += stride(from: 330, through: 900, by: 30)
        steps += stride(from: 960, through: 3600, by: 60)
        return steps
    }()

    static func stepIndex(for seconds: Int) -> Int {
        durationSteps.indices.min { abs(durationSteps[$0] - seconds) < abs(durationSteps[$1] - seconds) } ?? 0
    }

    /// Wheel positions (0…1). They roll freely; the settings follow them.
    @State private var timeWheel = 0.0
    @State private var roundsWheel = 0.0

    /// The length the Time wheel sets: the interval, or the part of
    /// Work & Rest picked on the display.
    private var editedSeconds: Int {
        get {
            guard workRest else { return totalSeconds }
            return editingRest ? restSeconds : workSeconds
        }
        nonmutating set {
            if !workRest {
                selectedMinutes = newValue / 60
                selectedSeconds = newValue % 60
            } else if editingRest {
                restSeconds = newValue
            } else {
                workSeconds = newValue
            }
        }
    }

    private func syncWheels() {
        timeWheel = Double(Self.stepIndex(for: editedSeconds)) / Double(Self.durationSteps.count - 1)
        roundsWheel = Double(rounds) / Double(Self.maxRounds)
    }

    // MARK: - Body

    var body: some View {
        let m = theme.material
        DeviceScreen {
            ScreenHeader(title: String(localized: "Chime"))
        } top: { compact in
            topRow(m, compact: compact).frame(height: compact ? 96 : 112)
        } display: {
            display(m)
        } bottom: { compact in
            bottomRow(m, compact: compact).frame(height: compact ? 110 : 132)
        }
        .background(theme.backgroundGradient.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.25), value: isActive)
        .animation(.easeInOut(duration: 0.2), value: workRest)
        .sheet(isPresented: $showSupport, onDismiss: { showTipLine = false }) {
            SupportView()
                .environmentObject(subscriptionManager)
        }
        .onAppear(perform: syncWheels)
        // A request made before this screen was up is still waiting here.
        .onReceive(AppRouter.shared.$chimeStartRequested) { requested in
            guard requested else { return }
            AppRouter.shared.chimeStartRequested = false
            startFromShortcut()
        }
        .onChange(of: workRest) { _ in syncWheels() }
        .onChange(of: editingRest) { _ in syncWheels() }
        .onChange(of: timeWheel) { value in
            let index = Int((value * Double(Self.durationSteps.count - 1)).rounded())
            // Leave a custom length (e.g. 37s) alone until the wheel really moves.
            if index != Self.stepIndex(for: editedSeconds) {
                editedSeconds = Self.durationSteps[index]
            }
        }
        .onChange(of: roundsWheel) { value in
            let r = Int((value * Double(Self.maxRounds)).rounded())
            if r != rounds { rounds = r }
        }
        // A session that ended by itself: its rounds are done, or the
        // auto-stop time in Settings was reached.
        .onChange(of: manager.finishedSession) { finished in
            if let finished { sessionEnded(finished, seconds: finished.seconds) }
        }
        // The chime keeps running on other tabs, like the TimeTell tab.
        .onDisappear {
            showTipLine = false
            summary = nil
        }
    }

    // MARK: - Top row: presets, rounds wheel, Work & Rest

    private func topRow(_ m: DeviceMaterial, compact: Bool) -> some View {
        HStack(spacing: 14) {
            Button(action: nextPreset) {
                VStack(spacing: 3) {
                    Image(systemName: "dial.medium.fill")
                        .font(.system(size: 20, weight: .bold))
                    Text("PRESET")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(0.5)
                }
                .frame(width: 58, height: 58)
            }
            .buttonStyle(.tactileRound(face: m.button, glyph: m.glyph))
            .frame(width: 72)
            .accessibilityLabel("Next preset")
            .accessibilityHint(workRest ? "Steps through work and rest presets" : "Steps through interval presets")

            VStack(spacing: 8) {
                EngravedText(String(localized: "Rounds"), size: 10, on: m.well)
                ThumbWheel(value: $roundsWheel, axis: .horizontal, color: m.wheel,
                           pointsPerUnit: CGFloat(Self.maxRounds) * 9,
                           accessibilityLabel: String(localized: "Rounds"),
                           accessibilityValue: rounds == 0 ? String(localized: "No limit") : "\(rounds)",
                           accessibilityStep: 1 / Double(Self.maxRounds))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .tactileWell(m.well)

            RockerSwitch(isOn: $workRest, symbol: "figure.run", material: m,
                         accessibilityLabel: String(localized: "Work and rest"))
                .padding(6)
                .tactileWell(m.well, radius: 36)
                .frame(width: compact ? 62 : 72)
                .frame(width: 72)
        }
        .disabled(isActive)
    }

    private func nextPreset() {
        if workRest {
            let i = workRestPresets.firstIndex { $0.work == workSeconds && $0.rest == restSeconds }
            let next = workRestPresets[((i ?? -1) + 1) % workRestPresets.count]
            workSeconds = next.work
            restSeconds = next.rest
        } else {
            let i = presets.firstIndex { $0.minutes == selectedMinutes && $0.seconds == selectedSeconds }
            let next = presets[((i ?? -1) + 1) % presets.count]
            selectedMinutes = next.minutes
            selectedSeconds = next.seconds
        }
        syncWheels()
    }

    // MARK: - Display

    private func display(_ m: DeviceMaterial) -> some View {
        ZStack {
            if isActive {
                runningFace(m).transition(.opacity)
            } else {
                setupFace(m).transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            HStack {
                DisplayPill(text: stateText, light: stateLight)
                Spacer()
                DisplayPill(text: rounds == 0 ? String(localized: "∞ rounds") : String(localized: "\(rounds) rounds"))
            }
            .padding(10)
        }
        .overlay(alignment: .bottom) {
            ZStack {
                // After a session: how it went, then (after a good one,
                // now and then) a gentle tip line. Never a pop-up.
                if showTipLine && !isActive {
                    TipLine { showSupport = true }
                } else if let summary, !isActive {
                    DisplayPill(text: summary.text, light: .on)
                        .transition(.opacity)
                } else {
                    DisplayPill(text: isActive ? (manager.isPaused ? String(localized: "Paused · tap to resume") : runningDetail)
                                               : roundsDetail)
                }
            }
            .padding(10)
        }
        .deviceDisplay(m)
    }

    private var stateText: String {
        if manager.isPaused { return String(localized: "Paused") }
        if manager.isRunning { return manager.isResting ? String(localized: "Rest") : (manager.plan.isWorkRest ? String(localized: "Work") : String(localized: "Chiming")) }
        return workRest ? String(localized: "Work & Rest") : String(localized: "Interval")
    }

    private var stateLight: DisplayPill.Light {
        if manager.isPaused { return .paused }
        return manager.isRunning ? .on : .idle
    }

    /// Before a session: the length the wheel sets, big.
    private func setupFace(_ m: DeviceMaterial) -> some View {
        VStack(spacing: 10) {
            if workRest {
                HStack(spacing: 12) {
                    partReadout(String(localized: "Work"), workSeconds, selected: !editingRest, m) { editingRest = false }
                    partReadout(String(localized: "Rest"), restSeconds, selected: editingRest, m) { editingRest = true }
                }
                .padding(.horizontal, 16)
                if displayStyle == .pixel {
                    PixelText(String(localized: "Tap Work or Rest\nthen roll the Time wheel"), pixel: 2, color: .white.opacity(0.55))
                } else if displayStyle == .led {
                    LedText(String(localized: "Tap Work or Rest, then roll the Time wheel"), size: 12, color: .white.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 16)
                } else {
                    Text("Tap Work or Rest, then roll the Time wheel")
                        .font(.footnote)
                        .foregroundStyle(displayStyle.ink.opacity(0.55))
                }
            } else if displayStyle == .pixel {
                PixelText(Self.clockText(totalSeconds), pixel: 10, maxWidth: 240)
                PixelText(String(localized: "chimes every \(intervalLabel(totalSeconds))\nroll the Time wheel"),
                          pixel: 2, maxWidth: 260, color: .white.opacity(0.55))
                    .padding(.top, 8)
            } else if displayStyle == .flip {
                FlipText(Self.clockText(totalSeconds), cardWidth: 66, maxWidth: 270)
                Text("chimes every \(intervalLabel(totalSeconds)) · roll the Time wheel")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            } else if displayStyle == .led {
                SegmentText(Self.clockText(totalSeconds), digitHeight: 84, maxWidth: 250)
                LedText(String(localized: "chimes every \(intervalLabel(totalSeconds)) · roll the Time wheel"),
                        size: 12, color: .white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
            } else {
                Text(Self.clockText(totalSeconds))
                    .font(clockFace.digitFont)
                    .foregroundStyle(displayStyle.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 20)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.15), value: totalSeconds)
                Text("chimes every \(intervalLabel(totalSeconds)) · roll the Time wheel")
                    .font(.footnote)
                    .foregroundStyle(displayStyle.ink.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func partReadout(_ title: String, _ seconds: Int, selected: Bool,
                             _ m: DeviceMaterial, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: displayStyle == .glass ? 4 : 10) {
                if displayStyle == .flip {
                    Text(title.uppercased())
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(selected ? 1 : 0.45))
                    FlipText(Self.clockText(seconds), cardWidth: 28, maxWidth: 120, dimmed: !selected)
                } else if displayStyle == .led {
                    LedText(title, size: 12, color: .white.opacity(selected ? 1 : 0.45))
                    SegmentText(Self.clockText(seconds), digitHeight: 40, maxWidth: 110,
                                color: .white.opacity(selected ? 1 : 0.35))
                } else if displayStyle == .pixel {
                    PixelText(title, pixel: 2, color: .white.opacity(selected ? 1 : 0.45))
                    PixelText(Self.clockText(seconds), pixel: 6, maxWidth: 120,
                              color: .white.opacity(selected ? 1 : 0.45))
                } else {
                    Text(title.uppercased())
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(displayStyle.ink.opacity(selected ? 1 : 0.45))
                    Text(Self.clockText(seconds))
                        .font(.system(size: 44, weight: .light, design: .rounded).monospacedDigit())
                        .foregroundStyle(displayStyle.ink.opacity(selected ? 1 : 0.45))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background {
                let box = RoundedRectangle(cornerRadius: displayStyle == .pixel ? 2 : (displayStyle == .led ? 8 : 14), style: .continuous)
                // The chosen part: a brighter frame, faintly filled.
                box.fill(displayStyle.ink.opacity(selected ? 0.07 : 0))
                box.strokeBorder(displayStyle.ink.opacity(selected ? 0.85 : 0.15), lineWidth: selected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(ChimeSessionSummary.duration(seconds))")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("The Time wheel sets this part")
    }

    /// During a session: the countdown ring. Tap it to pause.
    private func runningFace(_ m: DeviceMaterial) -> some View {
        GeometryReader { space in
            ClockFaceView(
                face: clockFace,
                progress: ringProgress,
                time: countdownText,
                caption: manager.caption,
                size: max(150, min(270, space.size.width - 40, space.size.height - 84)),
                dimmed: manager.isPaused,
                resting: manager.isResting,
                style: displayStyle
            )
            .accessibilityElement(children: .combine)
            .tapToPause(isActive: isActive, isPaused: manager.isPaused, toggle: pauseOrResume)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// "0:30", "25:00"
    static func clockText(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    // MARK: - Bottom row: pause, start, time wheel

    private func bottomRow(_ m: DeviceMaterial, compact: Bool) -> some View {
        HStack(spacing: 14) {
            PauseCap(isActive: isActive, isPaused: manager.isPaused, action: pauseOrResume)
                .frame(width: 72)

            StartStopButton(isActive: isActive, isEnabled: canStart, size: compact ? 96 : 118, action: startOrStop)
                .frame(maxWidth: .infinity)

            VStack(spacing: 6) {
                EngravedText(String(localized: "Time"), size: 9, on: m.well)
                ThumbWheel(value: $timeWheel, axis: .vertical, color: m.wheel,
                           pointsPerUnit: CGFloat(Self.durationSteps.count) * 10,
                           accessibilityLabel: workRest ? (editingRest ? String(localized: "Rest time") : String(localized: "Work time")) : String(localized: "Interval"),
                           accessibilityValue: ChimeSessionSummary.duration(editedSeconds),
                           accessibilityStep: 1 / Double(Self.durationSteps.count - 1))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .tactileWell(m.well)
            .frame(width: 72)
            .disabled(isActive)
        }
    }

    /// "20s", "1m", "1m 30s", "25m"
    static func shortLabel(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        if m == 0 { return "\(s)s" }
        return s == 0 ? "\(m)m" : "\(m)m \(s)s"
    }

    private var roundsDetail: String {
        if !planIsValid {
            return plan.isWorkRest ? String(localized: "Work and rest need 5 seconds or more") : String(localized: "Minimum interval is 5 seconds")
        }
        if rounds == 0 { return String(localized: "Until you stop") }
        return String(localized: "Ends after \(ChimeSessionSummary.duration(plan.seconds(forRounds: rounds)))")
    }

    private func roundButton(_ icon: String, label: String, enabled: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.bold())
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.tactileRound(face: theme.keyFace, glyph: .white, depth: 3))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityLabel(label)
    }

    // MARK: - Running View (countdown ring)

    /// The countdown, drawn in the clock face chosen in Settings. It takes
    /// the space that's left, so it fits smaller phones like the iPhone SE.
    /// Tap it to pause or resume.
    /// "Chimes every 30s", or what comes next in Work & Rest.
    private var runningDetail: String {
        let plan = manager.plan
        guard plan.isWorkRest else { return String(localized: "Chimes every \(intervalLabel(manager.intervalSeconds))") }
        if manager.isResting { return String(localized: "Next: work \(intervalLabel(plan.work))") }
        let round = manager.intervalCount / 2 + 1
        if manager.totalRounds > 0 && round >= manager.totalRounds { return String(localized: "Last round") }
        return String(localized: "Next: rest \(intervalLabel(plan.rest))")
    }

    private var ringProgress: Double {
        let length = manager.currentPartLength
        guard length > 0 else { return 1 }
        return Double(manager.secondsRemaining) / Double(length)
    }

    private var countdownText: String {
        let m = manager.secondsRemaining / 60
        let s = manager.secondsRemaining % 60
        return m > 0 ? String(format: "%d:%02d", m, s) : "\(s)"
    }

    private func intervalLabel(_ total: Int) -> String {
        let m = total / 60
        let s = total % 60
        if m > 0 && s > 0 { return String(localized: "\(m)m \(s)s") }
        if m > 0 { return String(localized: "\(m) min") }
        return String(localized: "\(s)s")
    }

    // MARK: - Actions

    private var canStart: Bool {
        isActive || planIsValid
    }

    private func startOrStop() {
        if isActive {
            endSession()
        } else {
            start()
        }
    }

    private func start() {
        guard planIsValid else { return }
        showTipLine = false
        summary = nil
        manager.intervalSeconds = plan.work
        manager.restSeconds = plan.rest
        manager.totalRounds = rounds
        manager.start()
    }

    /// Siri or a shortcut asked for the chime: a session that is running
    /// starts over, as "start" asks.
    private func startFromShortcut() {
        if isActive { manager.stop() }
        start()
    }

    private func pauseOrResume() {
        if manager.isRunning {
            manager.pause()
        } else if manager.isPaused {
            manager.resume()
        }
    }

    private func endSession() {
        let sessionSeconds = manager.elapsed
        let ended = manager.end()
        sessionEnded(ended, seconds: sessionSeconds)
    }

    private func sessionEnded(_ ended: ChimeSessionSummary?, seconds sessionSeconds: Int) {
        withAnimation { summary = ended }
        if let ended {
            // The summary fades after a few seconds, unless a newer one replaced it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                if summary == ended { withAnimation { summary = nil } }
            }
        }
        let moment = GoodMoments.afterSession(seconds: sessionSeconds)
        withAnimation {
            showTipLine = moment == .tipLine
        }
        if moment == .askForRating {
            // A moment after the session ends, never during one.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { requestReview() }
        }
    }
}

// MARK: - Preview

struct IntervalTimerView_Previews: PreviewProvider {
    static var previews: some View {
        IntervalTimerView()
            .environmentObject(SubscriptionManager())
    }
}
