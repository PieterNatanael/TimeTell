//
//  IntervalTimerView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 16/04/25.
//

import SwiftUI
import StoreKit

struct IntervalTimerView: View {

    @StateObject private var manager = IntervalTimerManager()
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @CurrentClockFace private var clockFace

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

    // MARK: - Body

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(title: "Chime")

                if isActive {
                    runningView
                        .transition(.opacity)
                } else {
                    setupView
                        .transition(.opacity)
                    Spacer()
                }

                // After a session: how it went, then (after a good one,
                // now and then) a gentle tip line. Never a pop-up.
                ZStack {
                    if showTipLine && !isActive {
                        TipLine { showSupport = true }
                    } else if let summary, !isActive {
                        Label(summary.text, systemImage: summary.autoStopped ? "timer"
                                                         : summary.completed ? "checkmark.circle" : "bell")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.85))
                            .transition(.opacity)
                    }
                }
                .frame(minHeight: 24)
                .padding(.bottom, 10)

                StartStopButton(isActive: isActive, isEnabled: canStart, action: startOrStop)
                    .padding(.bottom, 20)
            }
            .animation(.easeInOut(duration: 0.25), value: isActive)
        }
        .sheet(isPresented: $showSupport, onDismiss: { showTipLine = false }) {
            SupportView()
                .environmentObject(subscriptionManager)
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

    // MARK: - Setup View (mode, presets, pickers, rounds)

    private var setupView: some View {
        VStack(spacing: 14) {
            modeSwitch

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                if workRest {
                    ForEach(workRestPresets, id: \.work) { preset in
                        presetButton(label: "\(Self.shortLabel(preset.work)) / \(Self.shortLabel(preset.rest))",
                                     selected: workSeconds == preset.work && restSeconds == preset.rest) {
                            workSeconds = preset.work
                            restSeconds = preset.rest
                        }
                        .accessibilityLabel("\(Self.shortLabel(preset.work)) work, \(Self.shortLabel(preset.rest)) rest")
                    }
                } else {
                    ForEach(presets, id: \.label) { preset in
                        presetButton(label: preset.label,
                                     selected: selectedMinutes == preset.minutes && selectedSeconds == preset.seconds) {
                            selectedMinutes = preset.minutes
                            selectedSeconds = preset.seconds
                        }
                    }
                }
            }
            .padding(.horizontal)

            // Custom pickers
            VStack(spacing: 6) {
                if workRest {
                    partSwitch
                } else {
                    Text("Or set custom interval")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.7))
                }

                HStack(spacing: 0) {
                    Picker("Minutes", selection: minutesBinding) {
                        ForEach(0..<60) { m in Text("\(m) min").tag(m) }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()

                    Picker("Seconds", selection: secondsBinding) {
                        ForEach(0..<60) { s in Text("\(s) sec").tag(s) }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()
                }
                .frame(height: 120)
                // White numbers on the colored background.
                .environment(\.colorScheme, .dark)
                .background(Color.white.opacity(0.15))
                .cornerRadius(16)
                .padding(.horizontal)
            }

            roundsRow
        }
        .padding(.top, 4)
    }

    private func presetButton(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(selected ? theme.buttonFill : Color.white.opacity(0.2))
                .foregroundColor(selected ? theme.buttonText : .white)
                .cornerRadius(12)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Interval or Work & Rest.
    private var modeSwitch: some View {
        segmented([("Interval", !workRest, { workRest = false }),
                   ("Work & Rest", workRest, { workRest = true })])
            .padding(.horizontal)
    }

    /// Which part the wheels set: "Work 0:40 | Rest 0:20".
    private var partSwitch: some View {
        segmented([("Work \(ChimeSessionSummary.duration(workSeconds))", !editingRest, { editingRest = false }),
                   ("Rest \(ChimeSessionSummary.duration(restSeconds))", editingRest, { editingRest = true })],
                  font: .subheadline.bold().monospacedDigit())
            .padding(.horizontal)
    }

    private func segmented(_ items: [(title: String, selected: Bool, action: () -> Void)],
                           font: Font = .subheadline.bold()) -> some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.title) { item in
                Button(action: item.action) {
                    Text(item.title)
                        .font(font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(item.selected ? theme.buttonFill : Color.clear)
                        .foregroundColor(item.selected ? theme.buttonText : .white)
                        .clipShape(Capsule())
                }
                .accessibilityAddTraits(item.selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.white.opacity(0.15))
        .clipShape(Capsule())
    }

    /// The wheels set the interval, or the work or rest part.
    private var minutesBinding: Binding<Int> {
        guard workRest else { return $selectedMinutes }
        let part = editingRest ? $restSeconds : $workSeconds
        return Binding(get: { part.wrappedValue / 60 },
                       set: { part.wrappedValue = $0 * 60 + part.wrappedValue % 60 })
    }

    private var secondsBinding: Binding<Int> {
        guard workRest else { return $selectedSeconds }
        let part = editingRest ? $restSeconds : $workSeconds
        return Binding(get: { part.wrappedValue % 60 },
                       set: { part.wrappedValue = part.wrappedValue / 60 * 60 + $0 })
    }

    /// "20s", "1m", "1m 30s", "25m"
    static func shortLabel(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        if m == 0 { return "\(s)s" }
        return s == 0 ? "\(m)m" : "\(m)m \(s)s"
    }

    /// "Rounds: No limit" or a number; the session ends by itself after them.
    private var roundsRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Rounds", systemImage: "repeat")
                    .font(.headline)
                Text(roundsDetail)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            roundButton("minus", label: "Fewer rounds", enabled: rounds > 0) { rounds -= 1 }
            Text(rounds == 0 ? "No limit" : "\(rounds)")
                .font(.headline.monospacedDigit())
                .frame(minWidth: 64)
                .accessibilityHidden(true)
            roundButton("plus", label: "More rounds", enabled: rounds < Self.maxRounds) { rounds += 1 }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.15))
        .cornerRadius(16)
        .padding(.horizontal)
        .accessibilityElement(children: .contain)
        .accessibilityValue(rounds == 0 ? "No limit" : "\(rounds) rounds")
    }

    private var roundsDetail: String {
        if !planIsValid {
            return plan.isWorkRest ? "Work and rest need 5 seconds or more" : "Minimum interval is 5 seconds"
        }
        if rounds == 0 { return "Until you stop" }
        return "Ends after \(ChimeSessionSummary.duration(plan.seconds(forRounds: rounds)))"
    }

    private func roundButton(_ icon: String, label: String, enabled: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.bold())
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(enabled ? 0.25 : 0.1))
                .clipShape(Circle())
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityLabel(label)
    }

    // MARK: - Running View (countdown ring)

    /// The countdown, drawn in the clock face chosen in Settings. It takes
    /// the space that's left, so it fits smaller phones like the iPhone SE.
    /// Tap it to pause or resume.
    private var runningView: some View {
        VStack(spacing: 12) {
            GeometryReader { space in
                ClockFaceView(
                    face: clockFace,
                    progress: ringProgress,
                    time: countdownText,
                    caption: manager.caption,
                    size: max(160, min(280, space.size.width - 48, space.size.height - 16)),
                    dimmed: manager.isPaused
                )
                .accessibilityElement(children: .combine)
                .tapToPause(isActive: isActive, isPaused: manager.isPaused, toggle: pauseOrResume)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Text(manager.isPaused ? "Paused · tap to resume" : runningDetail)
                .font(.subheadline)
                .foregroundColor(.white.opacity(manager.isPaused ? 0.85 : 0.6))
        }
        .padding(.bottom, 12)
        .animation(.easeInOut(duration: 0.2), value: manager.isPaused)
    }

    /// "Chimes every 30s", or what comes next in Work & Rest.
    private var runningDetail: String {
        let plan = manager.plan
        guard plan.isWorkRest else { return "Chimes every \(intervalLabel(manager.intervalSeconds))" }
        if manager.isResting { return "Next: work \(intervalLabel(plan.work))" }
        let round = manager.intervalCount / 2 + 1
        if manager.totalRounds > 0 && round >= manager.totalRounds { return "Last round" }
        return "Next: rest \(intervalLabel(plan.rest))"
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
        if m > 0 && s > 0 { return "\(m)m \(s)s" }
        if m > 0 { return "\(m) min" }
        return "\(s)s"
    }

    // MARK: - Actions

    private var canStart: Bool {
        isActive || planIsValid
    }

    private func startOrStop() {
        if isActive {
            endSession()
        } else {
            showTipLine = false
            summary = nil
            manager.intervalSeconds = plan.work
            manager.restSeconds = plan.rest
            manager.totalRounds = rounds
            manager.start()
        }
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
