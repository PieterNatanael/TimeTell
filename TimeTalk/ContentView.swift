//
//  ContentView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 07/03/24.
//

import SwiftUI

struct ContentView: View {

    @StateObject private var timerManager = TimerManager()
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme

    @State private var ringProgress: Double = 0
    @State private var showSupport = false
    @State private var showTipLine = false

    // MARK: - Body

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(title: "Time Tell")

                Spacer()

                // Arc ring + timer
                ZStack {
                    // Faint track
                    Circle()
                        .stroke(Color.white.opacity(0.15), lineWidth: 25)
                        .frame(width: 280, height: 280)

                    // Speech-progress arc (fills toward the next announcement)
                    Circle()
                        .trim(from: 0, to: ringProgress)
                        .stroke(
                            Color.white.opacity(0.85),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.4), value: ringProgress)
                        .frame(width: 280, height: 280)

                    // Center: time + hint
                    VStack(spacing: 8) {
                        Text(TimerManager.displayString(for: timerManager.elapsed))
                            .font(.system(size: 80, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(maxWidth: 230)

                        Text("speaks every \(TimerManager.intervalLabel(timerManager.announceEvery))")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(accessibilityTime)
                }

                Spacer()

                intervalPicker
                    .padding(.bottom, 16)

                // State label
                Text(stateLabel)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.45))
                    .frame(height: 20)

                // After a good session, a gentle tip line (never a pop-up)
                if showTipLine && !timerManager.isTimerRunning {
                    TipLine { showSupport = true }
                        .padding(.top, 4)
                }
                Spacer().frame(height: 8)

                controls
                    .padding(.bottom, 16)
            }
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

    // MARK: - Controls

    /// Start → (Pause ⇄ Resume) → Stop. Pause is the big button so an
    /// accidental tap never throws a session away; Stop ends it.
    private var controls: some View {
        VStack(spacing: 10) {
            Button(action: primaryAction) {
                Text(primaryLabel)
                    .font(.title)
                    .padding()
                    .frame(width: 233)
                    .foregroundColor(timerManager.isTimerRunning ? .white : theme.buttonText)
                    .background(timerManager.isTimerRunning ? Color.orange.opacity(0.9) : theme.buttonFill)
                    .cornerRadius(25)
            }

            // Fixed height so the layout doesn't jump when Stop appears.
            ZStack {
                if timerManager.isTimerRunning || timerManager.isPaused {
                    Button("Stop", action: stop)
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 8)
                        .background(Color.red.opacity(0.85))
                        .cornerRadius(18)
                        .accessibilityHint("Ends the session and resets the time")
                }
            }
            .frame(height: 40)
        }
    }

    private var primaryLabel: String {
        if timerManager.isTimerRunning { return "Pause" }
        if timerManager.isPaused { return "Resume" }
        return "Start"
    }

    private func primaryAction() {
        if timerManager.isTimerRunning {
            timerManager.pauseTimer()
        } else if timerManager.isPaused {
            timerManager.startTimer()
        } else {
            showTipLine = false
            timerManager.resetTimer()   // clears a timer stopped by the safety limit
            timerManager.startTimer()
        }
    }

    private func stop() {
        let sessionSeconds = timerManager.elapsed
        timerManager.resetTimer()
        withAnimation {
            showTipLine = GoodMoments.shouldMentionSupport(afterSessionSeconds: sessionSeconds)
        }
    }

    private var accessibilityTime: String {
        let time = TimerManager.spokenPhrase(for: timerManager.elapsed) ?? "0 seconds"
        return "\(time), speaks every \(TimerManager.spokenPhrase(for: timerManager.announceEvery) ?? "")"
    }

    // MARK: - Helpers

    private var stateLabel: String {
        if timerManager.isTimerRunning { return "Running" }
        if timerManager.isPaused { return "Paused" }
        return ""
    }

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
