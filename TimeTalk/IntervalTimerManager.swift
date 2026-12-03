//
//  IntervalTimerManager.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 16/04/25.
//
//  The interval timer on the Chime tab. Every `intervalSeconds` it plays a
//  bell and says "Interval 3", looping until Stop. It can be paused and resumed.
//
//  Like the TimeTell tab, time is measured from the start date, not by
//  counting ticks, so it stays right if iOS delays ticks or briefly suspends
//  the app. A silent audio loop keeps the app running in the background; it
//  is restarted after phone calls, Siri and headphone changes.
//

import Foundation
import AVFoundation
import UIKit

final class IntervalTimerManager: ObservableObject {

    // MARK: - Settings

    static let minimumInterval = 5
    /// A chime this many seconds late (the app was suspended) is skipped
    /// rather than ringing at the wrong moment.
    static let lateTolerance = 5
    /// Safety stop so a forgotten timer doesn't run (and drain the battery) forever.
    static let safetyLimit = 12 * 3600

    // MARK: - Published State

    @Published private(set) var isRunning = false
    /// Stopped part-way through a session; Resume carries on.
    @Published private(set) var isPaused = false
    /// Length of one interval. Set it before `start()`.
    @Published var intervalSeconds: Int = 30 {
        didSet { if !isRunning && !isPaused { secondsRemaining = intervalSeconds } }
    }
    @Published private(set) var secondsRemaining: Int = 30
    /// Chimes so far in this session.
    @Published private(set) var intervalCount: Int = 0
    /// Whole seconds since Start, not counting pauses.
    @Published private(set) var elapsed: Int = 0

    // MARK: - Hooks (replaced in tests so nothing plays)

    var playChime: () -> Void = {}
    var speak: (String) -> Void = { _ in }

    // MARK: - Private

    private let now: () -> Date
    private var startDate: Date?
    private var accumulated: TimeInterval = 0
    private var ticker: DispatchSourceTimer?

    private let speech = AVSpeechSynthesizer()

    // One engine plays the silent keep-alive loop and the bell.
    private let audioEngine = AVAudioEngine()
    private let silentNode = AVAudioPlayerNode()
    private let chimeNode = AVAudioPlayerNode()
    private var audioEngineReady = false
    private lazy var chimeBuffer: AVAudioPCMBuffer? = ChimeSound.bell.buffer(format: Self.format)
    private var observers: [NSObjectProtocol] = []

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    // MARK: - Init

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
        playChime = { [weak self] in self?.ring() }
        speak = { [weak self] text in self?.say(text) }
        observeAudioInterruptions()
    }

    deinit {
        ticker?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: - Public Interface

    /// Starts a new session from zero.
    func start() {
        guard !isRunning, intervalSeconds >= Self.minimumInterval else { return }
        stop()
        run()
    }

    /// Pauses mid-session, keeping the time and count.
    func pause() {
        guard isRunning else { return }
        if let startDate { accumulated += now().timeIntervalSince(startDate) }
        startDate = nil
        isRunning = false
        isPaused = true
        ticker?.cancel()
        ticker = nil
        UIApplication.shared.isIdleTimerDisabled = false
        stopKeepAlive()
    }

    /// Carries on from a pause.
    func resume() {
        guard isPaused else { return }
        run()
    }

    /// Ends the session and resets everything.
    func stop() {
        pause()
        isPaused = false
        accumulated = 0
        elapsed = 0
        intervalCount = 0
        secondsRemaining = intervalSeconds
    }

    // MARK: - Time Logic

    private func run() {
        isRunning = true
        isPaused = false
        startDate = now()
        UIApplication.shared.isIdleTimerDisabled = true
        startKeepAlive()

        // Tick often so the display changes close to the real second boundary;
        // the value itself always comes from the clock.
        let ticker = DispatchSource.makeTimerSource(queue: .main)
        ticker.schedule(deadline: .now() + 0.25, repeating: 0.25, leeway: .milliseconds(50))
        ticker.setEventHandler { [weak self] in self?.tick() }
        ticker.resume()
        self.ticker = ticker
    }

    /// Re-reads the clock, updates the countdown and chimes when an interval ends.
    func tick() {
        guard isRunning, let startDate else { return }
        let total = Int(accumulated + now().timeIntervalSince(startDate))
        if total != elapsed { elapsed = total }

        let remaining = intervalSeconds - total % intervalSeconds
        if remaining != secondsRemaining { secondsRemaining = remaining }

        let count = total / intervalSeconds
        if count > intervalCount {
            intervalCount = count
            // After a suspension, skip chimes that are already late.
            if total - count * intervalSeconds <= Self.lateTolerance {
                playChime()
                let text = "Interval \(count)"
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                    guard let self, self.isRunning else { return }
                    self.speak(text)
                }
            }
        }

        if total >= Self.safetyLimit {
            speak("Chime stopped after \(Self.safetyLimit / 3600) hours")
            stop()
        }
    }

    // MARK: - Sound

    private func ring() {
        guard let chimeBuffer else { return }
        if !audioEngine.isRunning { startKeepAlive() }
        chimeNode.stop()
        chimeNode.scheduleBuffer(chimeBuffer, at: nil)
        chimeNode.play()
    }

    private func say(_ text: String) {
        // Speed and voice come from Settings (see SpeechVoice in Extras.swift).
        speech.speak(SpeechVoice.utterance(text))
    }

    // MARK: - Keep-Alive (silent audio loop)

    private func startKeepAlive() {
        let format = Self.format
        if !audioEngineReady {
            audioEngine.attach(silentNode)
            audioEngine.attach(chimeNode)
            audioEngine.connect(silentNode, to: audioEngine.mainMixerNode, format: format)
            audioEngine.connect(chimeNode, to: audioEngine.mainMixerNode, format: format)
            audioEngineReady = true
        }

        let frameCount: AVAudioFrameCount = 44_100
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount   // zero-filled = silence

        silentNode.stop()
        silentNode.scheduleBuffer(buffer, at: nil, options: .loops)
        do {
            // The session mixes with other audio (see AppDelegate), so this
            // never stops the user's music or podcast.
            try AVAudioSession.sharedInstance().setActive(true)
            if !audioEngine.isRunning { try audioEngine.start() }
            silentNode.play()
        } catch {
            print("IntervalTimerManager keep-alive error: \(error)")
        }
    }

    private func stopKeepAlive() {
        silentNode.stop()
        chimeNode.stop()
        audioEngine.stop()
    }

    /// Phone calls, Siri, alarms and headphone changes stop the audio engine,
    /// and with it the background keep-alive. Restart it when they're over.
    private func observeAudioInterruptions() {
        let center = NotificationCenter.default
        let restart: (Notification) -> Void = { [weak self] _ in
            guard let self, self.isRunning, !self.audioEngine.isRunning else { return }
            self.startKeepAlive()
        }

        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            restart(note)
        })
        observers.append(center.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: audioEngine, queue: .main, using: restart
        ))
        observers.append(center.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main, using: restart
        ))
    }
}

// MARK: - Chime sound

/// The bell is synthesized, so the app needs no sound file.
/// A few decaying partials at bell-like (slightly inharmonic) ratios.
enum ChimeSound {
    case bell

    /// (frequency ratio, loudness, seconds to fade to ~37%)
    private var partials: [(ratio: Double, amplitude: Double, decay: Double)] {
        switch self {
        case .bell:
            return [(1.0, 1.0, 1.4), (2.0, 0.45, 0.9), (2.76, 0.3, 0.6), (5.4, 0.12, 0.3)]
        }
    }

    private var fundamental: Double { 660 }   // about E5
    var duration: Double { 2.5 }

    /// Peak level, kept below full scale so the bell sits gently over music.
    static let peak: Float = 0.6

    func buffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frames = AVAudioFrameCount(duration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames

        // Short fades at both ends so the bell never clicks on or off.
        let attack = 0.005 * sampleRate
        let release = 0.5 * sampleRate
        var loudest: Float = 0
        for i in 0..<Int(frames) {
            let t = Double(i) / sampleRate
            var sample = 0.0
            for p in partials {
                sample += p.amplitude * exp(-t / p.decay) * sin(2 * .pi * fundamental * p.ratio * t)
            }
            sample *= min(1, Double(i) / attack, Double(Int(frames) - i) / release)
            channel[i] = Float(sample)
            loudest = max(loudest, abs(channel[i]))
        }
        if loudest > 0 {
            let gain = Self.peak / loudest
            for i in 0..<Int(frames) { channel[i] *= gain }
        }
        return buffer
    }
}
