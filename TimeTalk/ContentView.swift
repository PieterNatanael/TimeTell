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

    @State private var ringProgress: Double = 0
    @State private var showSupport = false
    @State private var showTipLine = false
    @Environment(\.requestReview) private var requestReview

    private var isActive: Bool { timerManager.isTimerRunning || timerManager.isPaused }

    // MARK: - Body

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(title: "Time Tell")

                // Ring + time, drawn in the chosen clock face. It takes the
                // space that's left, so it never runs into the buttons on
                // smaller phones like the iPhone SE.
                GeometryReader { space in
                    clock(size: min(280, space.size.width - 48, space.size.height - 16))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                intervalPicker
                    .padding(.bottom, 12)

                // A first-time hint while running; after a good session, a
                // gentle tip line (never a pop-up).
                ZStack {
                    if timerManager.isTimerRunning && TapToPauseHint.shouldShow() {
                        TapToPauseHintLabel()
                    } else if showTipLine && !isActive {
                        TipLine { showSupport = true }
                    }
                }
                .frame(minHeight: 24)
                .padding(.bottom, 10)

                StartStopButton(isActive: isActive, action: startOrStop)
                    .padding(.bottom, 20)
            }
            .animation(.easeInOut(duration: 0.2), value: isActive)
        }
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
    }

    /// Tap the clock to pause or resume.
    private func clock(size: CGFloat) -> some View {
        ClockFaceView(
            face: clockFace,
            progress: ringProgress,
            time: TimerManager.displayString(for: timerManager.elapsed),
            caption: timerManager.isPaused
                ? "Paused · tap to resume"
                : "speaks every \(TimerManager.intervalLabel(timerManager.announceEvery))",
            size: max(size, 160),
            dimmed: timerManager.isPaused
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityTime)
        .tapToPause(isActive: isActive, isPaused: timerManager.isPaused, toggle: pauseOrResume)
    }

    // MARK: - Interval picker

    /// How often the time is spoken. Can be changed while running.
    private var intervalPicker: some View {
        HStack(spacing: 8) {
            ForEach(TimerManager.intervalChoices, id: \.self) { seconds in
                let selected = timerManager.announceEvery == seconds
                Button {
                    timerManager.announceEvery = seconds
                    updateRing()
                } label: {
                    Text(TimerManager.intervalLabel(seconds))
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? theme.buttonFill : Color.white.opacity(0.2))
                        .foregroundColor(selected ? theme.buttonText : .white)
                        .cornerRadius(10)
                }
                .accessibilityLabel("Speak every \(TimerManager.spokenPhrase(for: seconds) ?? "")")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(maxWidth: 300)
        .padding(.horizontal)
    }

    // MARK: - Actions

    private func startOrStop() {
        if isActive {
            stop()
        } else {
            showTipLine = false
            TapToPauseHint.noteStart()
            timerManager.resetTimer()   // clears a timer stopped by the safety limit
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
        let time = TimerManager.spokenPhrase(for: timerManager.elapsed) ?? "0 seconds"
        return "\(time), speaks every \(TimerManager.spokenPhrase(for: timerManager.announceEvery) ?? "")"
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
