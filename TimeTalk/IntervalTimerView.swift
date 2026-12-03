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

    @State private var selectedMinutes = 0
    @State private var selectedSeconds = 30
    @State private var showSupport = false
    @State private var showTipLine = false
    @Environment(\.requestReview) private var requestReview

    private let presets: [(label: String, minutes: Int, seconds: Int)] = [
        ("15s",  0, 15),
        ("30s",  0, 30),
        ("1 min", 1,  0),
        ("5 min", 5,  0),
        ("10 min",10,  0),
        ("25 min",25,  0),
    ]

    private var totalSeconds: Int { selectedMinutes * 60 + selectedSeconds }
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

                // A first-time hint while running; after a good session, a
                // gentle tip line (never a pop-up).
                ZStack {
                    if manager.isRunning && TapToPauseHint.shouldShow() {
                        TapToPauseHintLabel()
                    } else if showTipLine && !isActive {
                        TipLine { showSupport = true }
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
        // The chime keeps running on other tabs, like the TimeTell tab.
        .onDisappear {
            showTipLine = false
        }
    }

    // MARK: - Setup View (pickers + presets)

    private var setupView: some View {
        VStack(spacing: 20) {
            // Preset grid
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                ForEach(presets, id: \.label) { preset in
                    Button {
                        selectedMinutes = preset.minutes
                        selectedSeconds = preset.seconds
                    } label: {
                        Text(preset.label)
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(isSelected(preset) ? theme.buttonFill : Color.white.opacity(0.2))
                            .foregroundColor(isSelected(preset) ? theme.buttonText : .white)
                            .cornerRadius(12)
                    }
                }
            }
            .padding(.horizontal)

            // Custom pickers
            VStack(spacing: 4) {
                Text("Or set custom interval")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.7))

                HStack(spacing: 0) {
                    Picker("Minutes", selection: $selectedMinutes) {
                        ForEach(0..<60) { m in Text("\(m) min").tag(m) }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()

                    Picker("Seconds", selection: $selectedSeconds) {
                        ForEach(0..<60) { s in Text("\(s) sec").tag(s) }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()
                }
                .frame(height: 150)
                .background(Color.white.opacity(0.15))
                .cornerRadius(16)
                .padding(.horizontal)
            }

            // Validation hint
            if totalSeconds < IntervalTimerManager.minimumInterval {
                Text("Minimum interval is 5 seconds")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .padding(.top, 8)
    }

    private func isSelected(_ preset: (label: String, minutes: Int, seconds: Int)) -> Bool {
        selectedMinutes == preset.minutes && selectedSeconds == preset.seconds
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
                    caption: "Interval \(manager.intervalCount)",
                    size: max(160, min(280, space.size.width - 48, space.size.height - 16)),
                    dimmed: manager.isPaused
                )
                .accessibilityElement(children: .combine)
                .tapToPause(isActive: isActive, isPaused: manager.isPaused, toggle: pauseOrResume)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Text(manager.isPaused
                 ? "Paused · tap to resume"
                 : "Chimes every \(intervalLabel(manager.intervalSeconds))")
                .font(.subheadline)
                .foregroundColor(.white.opacity(manager.isPaused ? 0.85 : 0.6))
        }
        .padding(.bottom, 12)
        .animation(.easeInOut(duration: 0.2), value: manager.isPaused)
    }

    private var ringProgress: Double {
        guard manager.intervalSeconds > 0 else { return 1 }
        return Double(manager.secondsRemaining) / Double(manager.intervalSeconds)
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
        isActive || totalSeconds >= IntervalTimerManager.minimumInterval
    }

    private func startOrStop() {
        if isActive {
            endSession()
        } else {
            showTipLine = false
            TapToPauseHint.noteStart()
            manager.intervalSeconds = totalSeconds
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
        manager.stop()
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
