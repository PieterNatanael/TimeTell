//
//  IntervalTimerView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 16/04/25.
//

import SwiftUI

struct IntervalTimerView: View {

    @StateObject private var manager = IntervalTimerManager()
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme

    @State private var selectedMinutes = 0
    @State private var selectedSeconds = 30
    @State private var showSupport = false
    @State private var showTipLine = false
    @State private var sessionStart: Date?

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
        .onDisappear {
            manager.pause()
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
            if totalSeconds < 5 {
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

    private var actionButtons: some View {
        VStack(spacing: 12) {
            // Primary button — Start / Resume / Stop
            Button {
                if manager.isRunning {
                    endSession()
                } else if manager.isPaused {
                    manager.resume()
                } else {
                    showTipLine = false
                    sessionStart = Date()
                    manager.intervalSeconds = totalSeconds
                    manager.secondsRemaining = totalSeconds
                    manager.start()
                }
            } label: {
                Text(primaryButtonLabel)
                    .font(.title)
                    .padding()
                    .frame(width: 233)
                    .foregroundColor(manager.isRunning ? .white : theme.buttonText)
                    .background(manager.isRunning ? Color.red.opacity(0.85) : theme.buttonFill)
                    .cornerRadius(25)
            }
            .padding(.horizontal)
            .disabled(!manager.isRunning && !manager.isPaused && totalSeconds < 5)
            .opacity(!manager.isRunning && !manager.isPaused && totalSeconds < 5 ? 0.4 : 1)

            // Secondary: Reset — only visible when paused mid-session
            if manager.isPaused {
                Button("Reset") {
                    endSession()
                }
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.6))
            }
        }
    }

    private func endSession() {
        manager.stop()
        let sessionSeconds = sessionStart.map { Int(Date().timeIntervalSince($0)) } ?? 0
        sessionStart = nil
        withAnimation {
            showTipLine = GoodMoments.shouldMentionSupport(afterSessionSeconds: sessionSeconds)
        }
    }

    private var primaryButtonLabel: String {
        if manager.isRunning { return "Stop" }
        if manager.isPaused  { return "Resume" }
        return "Start"
    }
}

// MARK: - Preview

struct IntervalTimerView_Previews: PreviewProvider {
    static var previews: some View {
        IntervalTimerView()
            .environmentObject(SubscriptionManager())
    }
}
