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

                    // Speech-progress arc (fills toward each 30-second announcement)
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

                        Text("speaks every 30s")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.5))
                    }
                }

                Spacer()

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

                // Single button — Start / Stop (Stop resets automatically)
                Button(action: {
                    if timerManager.isTimerRunning {
                        let sessionSeconds = timerManager.elapsed
                        timerManager.resetTimer()
                        withAnimation {
                            showTipLine = GoodMoments.shouldMentionSupport(afterSessionSeconds: sessionSeconds)
                        }
                    } else {
                        showTipLine = false
                        timerManager.resetTimer()   // clears a timer stopped by the safety limit
                        timerManager.startTimer()
                    }
                }) {
                    Text(timerManager.isTimerRunning ? "Stop" : "Start")
                        .font(.title)
                        .padding()
                        .frame(width: 233)
                        .foregroundColor(timerManager.isTimerRunning ? .white : theme.buttonText)
                        .background(timerManager.isTimerRunning ? Color.red.opacity(0.85) : theme.buttonFill)
                        .cornerRadius(25)
                }
                .padding(.bottom, 32)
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

    // MARK: - Helpers

    private var stateLabel: String {
        timerManager.isTimerRunning ? "Running" : ""
    }

    /// Computes where we are within the current 30-second speech cycle (0 → 1).
    /// Disables animation on reset so the arc snaps back cleanly instead of sweeping backwards.
    private func updateRing() {
        let total = timerManager.elapsed
        let newProgress = Double(total % 30) / 30.0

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
