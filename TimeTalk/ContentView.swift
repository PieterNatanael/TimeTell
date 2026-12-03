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
    @EnvironmentObject private var notes: WorryViewModel
    @CurrentTheme private var theme
    @CurrentClockFace private var clockFace

    @State private var ringProgress: Double = 0
    @State private var showSupport = false
    @State private var showTipLine = false
    @Environment(\.requestReview) private var requestReview
    /// Length of the session just stopped, offered as "Save to Notes".
    @State private var lastSession: Int?
    @State private var savedToNotes = false

    // MARK: - Body

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(title: "Time Tell")

                Spacer()

                // Ring + time, drawn in the chosen clock face
                ClockFaceView(
                    face: clockFace,
                    progress: ringProgress,
                    time: TimerManager.displayString(for: timerManager.elapsed),
                    caption: "speaks every \(TimerManager.intervalLabel(timerManager.announceEvery))"
                )
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityTime)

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
            // After Stop, the same spot offers to save the session as a note.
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
                } else if let seconds = lastSession {
                    Button {
                        saveSession(seconds)
                    } label: {
                        Label(savedToNotes ? "Saved to Notes" : "Save \(TimerManager.displayString(for: seconds)) to Notes",
                              systemImage: savedToNotes ? "checkmark" : "square.and.pencil")
                            .font(.subheadline.bold())
                            .foregroundColor(theme.buttonText)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .background(theme.buttonFill.opacity(0.9))
                            .cornerRadius(18)
                    }
                    .disabled(savedToNotes)
                    .transition(.opacity)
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
            lastSession = nil
            timerManager.resetTimer()   // clears a timer stopped by the safety limit
            timerManager.startTimer()
        }
    }

    private func stop() {
        let sessionSeconds = timerManager.elapsed
        timerManager.resetTimer()
        let moment = GoodMoments.afterSession(seconds: sessionSeconds)
        withAnimation {
            showTipLine = moment == .tipLine
            savedToNotes = false
            lastSession = sessionSeconds >= Self.minimumSessionToSave ? sessionSeconds : nil
        }
        if moment == .askForRating {
            // A moment after the session ends, never during one.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { requestReview() }
        }
    }

    /// Very short sessions (an accidental Start) aren't worth a note.
    static let minimumSessionToSave = 10

    /// Adds "TimeTell session: 12:34" to the Notes tab.
    private func saveSession(_ seconds: Int) {
        guard notes.addNote(Self.sessionNoteText(for: seconds)) else { return }
        withAnimation { savedToNotes = true }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func sessionNoteText(for seconds: Int) -> String {
        "TimeTell session: \(TimerManager.displayString(for: seconds))"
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
