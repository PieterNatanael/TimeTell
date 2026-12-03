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

    @State private var selectedMinutes = 0
    @State private var selectedSeconds = 30
    @State private var showPaywall = false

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
            LinearGradient(
                colors: [Color(#colorLiteral(red: 0, green: 0.5898008943, blue: 1, alpha: 1)), .clear],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Title
                HStack {
                    Text("Chime")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)
                        .shadow(color: .white.opacity(0.25), radius: 2, x: 0, y: 0)
                        .shadow(color: .white.opacity(0.10), radius: 8, x: 0, y: 0)
                        .shadow(color: Color(red: 0.3, green: 0.65, blue: 1).opacity(0.18), radius: 2, x: 0, y: 1)
                        .padding()
                    Spacer()
                    if !subscriptionManager.isPremium {
                        Button {
                            showPaywall = true
                        } label: {
                            Text("Premium")
                                .font(.subheadline.bold())
                                .foregroundColor(Color(#colorLiteral(red: 0, green: 0.5898008943, blue: 1, alpha: 1)))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.white)
                                .cornerRadius(20)
                        }
                        .padding(.trailing)
                    }
                }

                if manager.isRunning || manager.isPaused {
                    runningView
                        .transition(.opacity)
                } else {
                    setupView
                        .transition(.opacity)
                }

                Spacer()

                if !subscriptionManager.isPremium && !manager.isRunning && !manager.isPaused {
                    Text("\(subscriptionManager.freeStartsLeft) free session\(subscriptionManager.freeStartsLeft == 1 ? "" : "s") left")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.35))
                        .padding(.bottom, 4)
                }

                actionButtons
                    .padding(.bottom, 24)
            }
            .animation(.easeInOut(duration: 0.25), value: manager.isRunning || manager.isPaused)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(subscriptionManager)
        }
        .onDisappear {
            manager.pause()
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
                            .background(isSelected(preset) ? Color.white : Color.white.opacity(0.2))
                            .foregroundColor(
                                isSelected(preset)
                                    ? Color(#colorLiteral(red: 0, green: 0.5898008943, blue: 1, alpha: 1))
                                    : .white
                            )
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
                    manager.stop()
                } else if manager.isPaused {
                    manager.resume()
                } else if subscriptionManager.isPremium || subscriptionManager.hasRemainingFreeStarts {
                    if !subscriptionManager.isPremium {
                        subscriptionManager.incrementStarts()
                    }
                    manager.intervalSeconds = totalSeconds
                    manager.secondsRemaining = totalSeconds
                    manager.start()
                } else {
                    showPaywall = true
                }
            } label: {
                Text(primaryButtonLabel)
                    .font(.title)
                    .padding()
                    .frame(width: 233)
                    .foregroundColor(manager.isRunning ? .white : .black)
                    .background(manager.isRunning ? Color.red.opacity(0.85) : Color.white)
                    .cornerRadius(25)
            }
            .padding(.horizontal)
            .disabled(!manager.isRunning && !manager.isPaused && totalSeconds < 5)
            .opacity(!manager.isRunning && !manager.isPaused && totalSeconds < 5 ? 0.4 : 1)

            // Secondary: Reset — only visible when paused mid-session
            if manager.isPaused {
                Button("Reset") {
                    manager.stop()
                }
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.6))
            }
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
