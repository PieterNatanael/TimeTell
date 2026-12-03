//
//  IntervalTimerManager.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 16/04/25.
//

import Foundation
import AVFoundation
import UIKit

/// Drives the interval chime timer.
/// Counts down from `intervalSeconds`, fires a chime + speech on each completion,
/// then immediately restarts — looping until `stop()` is called.
///
/// Keep-alive strategy:
///   • `isIdleTimerDisabled = true`  → screen stays on while running
///   • AVAudioEngine with a silent looping buffer → audio session stays active
///     so iOS does not suspend the app in the background
class IntervalTimerManager: ObservableObject {

    // MARK: - Published State

    @Published var isRunning = false
    @Published var intervalSeconds: Int = 30
    @Published var secondsRemaining: Int = 30
    @Published var intervalCount: Int = 0

    // MARK: - Private

    private var countdownTimer: DispatchSourceTimer?
    private let speech = AVSpeechSynthesizer()
    private var chimePlayer: AVAudioPlayer?

    // Silent audio engine — keeps the AVAudioSession alive in the background
    private let audioEngine = AVAudioEngine()
    private let silentNode = AVAudioPlayerNode()
    private var audioEngineReady = false

    // MARK: - Public Interface

    /// True when the timer has been paused mid-session (progress is preserved).
    var isPaused: Bool {
        !isRunning && (secondsRemaining < intervalSeconds || intervalCount > 0)
    }

    /// Fresh start — resets all progress then begins counting.
    func start() {
        guard !isRunning, intervalSeconds >= 5 else { return }
        isRunning = true
        secondsRemaining = intervalSeconds
        intervalCount = 0
        UIApplication.shared.isIdleTimerDisabled = true
        startKeepAlive()
        startCountdown()
    }

    /// Pause mid-session — stops the tick but keeps secondsRemaining and intervalCount intact.
    func pause() {
        guard isRunning else { return }
        isRunning = false
        countdownTimer?.cancel()
        countdownTimer = nil
        UIApplication.shared.isIdleTimerDisabled = false
        stopKeepAlive()
    }

    /// Resume from a paused state — continues from where it left off.
    func resume() {
        guard !isRunning, isPaused else { return }
        isRunning = true
        UIApplication.shared.isIdleTimerDisabled = true
        startKeepAlive()
        startCountdown()
    }

    /// Full stop — halts and resets everything back to initial state.
    func stop() {
        isRunning = false
        countdownTimer?.cancel()
        countdownTimer = nil
        UIApplication.shared.isIdleTimerDisabled = false
        stopKeepAlive()
        secondsRemaining = intervalSeconds
        intervalCount = 0
    }

    // MARK: - Countdown

    private func startCountdown() {
        countdownTimer = DispatchSource.makeTimerSource(queue: .main)
        countdownTimer?.schedule(deadline: .now() + 1, repeating: 1)
        countdownTimer?.setEventHandler { [weak self] in
            guard let self else { return }
            self.secondsRemaining -= 1
            if self.secondsRemaining <= 0 {
                self.intervalCount += 1
                self.fireChime()
                self.secondsRemaining = self.intervalSeconds
            }
        }
        countdownTimer?.resume()
    }

    // MARK: - Chime

    private func fireChime() {
        // Play the chime sound
        if let url = Bundle.main.url(forResource: "flute", withExtension: "mp3") {
            chimePlayer = try? AVAudioPlayer(contentsOf: url)
            chimePlayer?.play()
        }
        // Announce the interval count after the sound clears
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.isRunning else { return }
            let utterance = AVSpeechUtterance(string: "Interval \(self.intervalCount)")
            self.speech.speak(utterance)
        }
    }

    // MARK: - Keep-Alive (silent audio loop)

    /// Plays a silent PCM buffer on a loop through AVAudioEngine.
    /// This keeps the AVAudioSession active so iOS continues running the
    /// app in the background without suspending it.
    private func startKeepAlive() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return }

        if !audioEngineReady {
            audioEngine.attach(silentNode)
            audioEngine.connect(silentNode, to: audioEngine.mainMixerNode, format: format)
            audioEngineReady = true
        }

        // A zero-filled buffer is perfectly silent
        let frameCount: AVAudioFrameCount = 44100
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        silentNode.scheduleBuffer(buffer, at: nil, options: .loops)

        do {
            if !audioEngine.isRunning { try audioEngine.start() }
            silentNode.play()
        } catch {
            print("IntervalTimerManager keep-alive error: \(error)")
        }
    }

    private func stopKeepAlive() {
        silentNode.stop()
        audioEngine.stop()
    }
}
