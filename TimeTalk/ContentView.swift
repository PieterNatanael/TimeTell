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
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .ocean

    @State private var ringProgress: Double = 0
    @State private var showPaywall = false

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
                        Text(String(format: "%02d:%02d", timerManager.minutes, timerManager.seconds))
                            .font(.system(size: 80, weight: .thin, design: .rounded))
                            .foregroundColor(.white)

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

                // Free-starts hint (hidden for premium users)
                if !subscriptionManager.isPremium {
                    Text("\(subscriptionManager.freeStartsLeft) free session\(subscriptionManager.freeStartsLeft == 1 ? "" : "s") left")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.35))
                }
                Spacer().frame(height: 8)

                // Single button — Start / Stop (Stop resets automatically)
                Button(action: {
                    if timerManager.isTimerRunning {
                        timerManager.resetTimer()
                    } else if subscriptionManager.isPremium || subscriptionManager.hasRemainingFreeStarts {
                        if !subscriptionManager.isPremium {
                            subscriptionManager.incrementStarts()
                        }
                        timerManager.startTimer()
                    } else {
                        showPaywall = true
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
        .sheet(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(subscriptionManager)
        }
        // Reset when the user switches away to another tab
        .onDisappear {
            timerManager.resetTimer()
        }
        // Keep ring in sync every second
        .onChange(of: timerManager.seconds) { _ in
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
        let total = timerManager.minutes * 60 + timerManager.seconds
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
