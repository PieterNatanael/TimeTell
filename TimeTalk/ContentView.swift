//
//  ContentView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 07/03/24.
//

import SwiftUI
import StoreKit

struct ContentView: View {

    @StateObject private var timerManager = TimerManager()
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @CurrentClockFace private var clockFace
    @CurrentDisplayStyle private var displayStyle

    @AppStorage(SpeechSpeed.storageKey) private var speechSpeed: SpeechSpeed = .normal
    @AppStorage(AutoStop.storageKey) private var autoStop: AutoStop = AutoStop.defaultChoice
    @AppStorage(ScreenAwake.storageKey) private var keepScreenOn = true

    @State private var ringProgress: Double = 0
    @State private var showSupport = false
    @State private var showTipLine = false
    @Environment(\.requestReview) private var requestReview

    private var isActive: Bool { timerManager.isTimerRunning || timerManager.isPaused }

    // MARK: - Body

    var body: some View {
        let m = theme.material
        DeviceScreen { compact in
            ScreenHeader(title: "Time Tell")
            topRow(m, compact: compact).frame(height: compact ? 96 : 112)
            display(m)
            bottomRow(m, compact: compact).frame(height: compact ? 110 : 132)
        }
        .background(theme.backgroundGradient.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: isActive)
        .sheet(isPresented: $showSupport, onDismiss: { showTipLine = false }) {
            SupportView()
                .environmentObject(subscriptionManager)
        }
        // The timer keeps running (and talking) while another tab is open.
        .onDisappear {
            showTipLine = false
        }
        // Keep ring in sync every second
        .onChange(of: timerManager.elapsed) { _ in
            updateRing()
        }
        .onChange(of: timerManager.isTimerRunning) { running in
            if !running { updateRing() }
        }
        .onChange(of: keepScreenOn) { _ in ScreenAwake.update() }
    }

    // MARK: - Top row: voice speed, interval, keep screen on

    private func topRow(_ m: DeviceMaterial, compact: Bool) -> some View {
        HStack(spacing: 14) {
            Button(action: nextSpeed) {
                VStack(spacing: 3) {
                    Image(systemName: speechSpeed.symbol)
                        .font(.system(size: 20, weight: .bold))
                    Text(speechSpeed.shortName)
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(0.5)
                }
                .frame(width: 58, height: 58)
            }
            .buttonStyle(.tactileRound(face: m.button, glyph: m.glyph))
            .frame(width: 72)
            .accessibilityLabel("Speaking speed")
            .accessibilityValue(speechSpeed.name)
            .accessibilityHint("Changes how fast the time is spoken")

            VStack(spacing: 8) {
                EngravedText(String(localized: "Speak every"), size: 10, on: m.well)
                SlideSelector(selection: intervalIndex,
                              titles: TimerManager.intervalChoices.map(TimerManager.intervalLabel),
                              material: m, height: compact ? 44 : 54, fontSize: compact ? 16 : 17,
                              accessibilityLabel: String(localized: "Speak every"))
            }
            .padding(.horizontal, 10)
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
            get: { TimerManager.intervalChoices.firstIndex(of: timerManager.announceEvery) ?? 1 },
            set: { index in
                timerManager.announceEvery = TimerManager.intervalChoices[index]
                updateRing()
            }
        )
    }

    // MARK: - Display

    private func display(_ m: DeviceMaterial) -> some View {
        GeometryReader { space in
            clock(size: min(270, space.size.width - 40, space.size.height - 84))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .top) {
            HStack {
                DisplayPill(text: stateText, light: stateLight)
                Spacer()
                DisplayPill(text: String(localized: "Voice · \(speechSpeed.name)"))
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
                        DisplayPill(text: autoStop == .off ? String(localized: "No auto-stop") : String(localized: "Auto-stop \(autoStop.shortName)"))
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
        return String(localized: "Ready")
    }

    private var stateLight: DisplayPill.Light {
        if timerManager.isPaused { return .paused }
        return timerManager.isTimerRunning ? .on : .idle
    }

    /// Tap the clock to pause or resume.
    private func clock(size: CGFloat) -> some View {
        ClockFaceView(
            face: clockFace,
            progress: ringProgress,
            time: TimerManager.displayString(for: timerManager.elapsed),
            caption: caption,
            size: max(size, 150),
            dimmed: timerManager.isPaused,
            style: displayStyle
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityTime)
        .tapToPause(isActive: isActive, isPaused: timerManager.isPaused, toggle: pauseOrResume)
    }

    private var caption: String {
        if timerManager.isPaused { return String(localized: "Paused · tap to resume") }
        if timerManager.stoppedAutomatically && !isActive {
            return AutoStop.stoppedPhrase(after: timerManager.elapsed)
        }
        return String(localized: "speaks every \(TimerManager.intervalLabel(timerManager.announceEvery))")
    }

    // MARK: - Bottom row: pause, start, auto-stop

    private func bottomRow(_ m: DeviceMaterial, compact: Bool) -> some View {
        HStack(spacing: 14) {
            PauseCap(isActive: isActive, isPaused: timerManager.isPaused, action: pauseOrResume)
                .frame(width: 72)

            StartStopButton(isActive: isActive, size: compact ? 96 : 118, action: startOrStop)
                .frame(maxWidth: .infinity)

            Button(action: nextAutoStop) {
                VStack(spacing: 2) {
                    Text(autoStop == .off ? "∞" : autoStop.shortName)
                        .font(.system(size: 19, weight: .bold, design: .rounded).monospacedDigit())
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
        }
    }

    private func nextSpeed() {
        let all = SpeechSpeed.allCases
        let i = all.firstIndex(of: speechSpeed) ?? 0
        speechSpeed = all[(i + 1) % all.count]
    }

    private func nextAutoStop() {
        let all = AutoStop.allCases
        let i = all.firstIndex(of: autoStop) ?? 0
        autoStop = all[(i + 1) % all.count]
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
        if timerManager.isTimerRunning {
            timerManager.pauseTimer()
        } else if timerManager.isPaused {
            timerManager.startTimer()
        }
    }

    private func stop() {
        let sessionSeconds = timerManager.elapsed
        timerManager.resetTimer()
        let moment = GoodMoments.afterSession(seconds: sessionSeconds)
        withAnimation {
            showTipLine = moment == .tipLine
        }
        if moment == .askForRating {
            // A moment after the session ends, never during one.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { requestReview() }
        }
    }

    private var accessibilityTime: String {
        let time = TimerManager.spokenPhrase(for: timerManager.elapsed) ?? String(localized: "0 seconds")
        return String(localized: "\(time), speaks every \(TimerManager.spokenPhrase(for: timerManager.announceEvery) ?? "")")
    }

    // MARK: - Helpers

    /// Computes where we are within the current 30-second speech cycle (0 → 1).
    /// Disables animation on reset so the arc snaps back cleanly instead of sweeping backwards.
    private func updateRing() {
        let total = timerManager.elapsed
        let every = timerManager.announceEvery
        let newProgress = Double(total % every) / Double(every)

        if newProgress < ringProgress - 0.5 {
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
