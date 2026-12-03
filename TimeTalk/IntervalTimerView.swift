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

    // MARK: - Body

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(title: "Chime")

                if manager.isRunning || manager.isPaused {
                    runningView
                        .transition(.opacity)
                } else {
                    setupView
                        .transition(.opacity)
                }

                Spacer()

                // After a good session, a gentle tip line (never a pop-up)
                if showTipLine && !manager.isRunning && !manager.isPaused {
                    TipLine { showSupport = true }
                        .padding(.bottom, 8)
                }

                actionButtons
                    .padding(.bottom, 24)
            }
            .animation(.easeInOut(duration: 0.25), value: manager.isRunning || manager.isPaused)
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

    private var runningView: some View {
        VStack(spacing: 20) {
            ZStack {
                // Track
                Circle()
                    .stroke(Color.white.opacity(0.2), lineWidth: 28)
                    .frame(width: 240, height: 240)

                // Progress
                Circle()
                    .trim(from: 0, to: ringProgress)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: ringProgress)
                    .frame(width: 240, height: 240)

                // Center labels
                VStack(spacing: 6) {
                    Text(countdownText)
                        .font(.system(size: 68, weight: .thin, design: .rounded))
                        .foregroundColor(.white)
                    Text("Interval \(manager.intervalCount)")
                        .font(.title3)
                        .foregroundColor(.white.opacity(0.75))
                }
            }
            .padding(.top, 16)

            Text("Chimes every \(intervalLabel(manager.intervalSeconds))")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.6))
        }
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

    // MARK: - Action Buttons

    /// Start → (Pause ⇄ Resume) → Stop, like the TimeTell tab. Pause is the
    /// big button so an accidental tap never throws a session away.
    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button(action: primaryAction) {
                Text(primaryButtonLabel)
                    .font(.title)
                    .padding()
                    .frame(width: 233)
                    .foregroundColor(manager.isRunning ? .white : theme.buttonText)
                    .background(manager.isRunning ? Color.orange.opacity(0.9) : theme.buttonFill)
                    .cornerRadius(25)
            }
            .padding(.horizontal)
            .disabled(!canStart)
            .opacity(canStart ? 1 : 0.4)

            // Fixed height so the layout doesn't jump when Stop appears.
            ZStack {
                if manager.isRunning || manager.isPaused {
                    Button("Stop", action: endSession)
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 8)
                        .background(Color.red.opacity(0.85))
                        .cornerRadius(18)
                        .accessibilityHint("Ends the session and resets the count")
                }
            }
            .frame(height: 40)
        }
    }

    private var canStart: Bool {
        manager.isRunning || manager.isPaused || totalSeconds >= IntervalTimerManager.minimumInterval
    }

    private var primaryButtonLabel: String {
        if manager.isRunning { return "Pause" }
        if manager.isPaused  { return "Resume" }
        return "Start"
    }

    private func primaryAction() {
        if manager.isRunning {
            manager.pause()
        } else if manager.isPaused {
            manager.resume()
        } else {
            showTipLine = false
            manager.intervalSeconds = totalSeconds
            manager.start()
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
