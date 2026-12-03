//
//  TimerManager.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 15/02/25.
//
//  The talking stopwatch on the TimeTell tab. Every 15 s, 30 s, 1 min or
//  5 min (the user's choice) it says the elapsed time out loud
//  ("1 minute and 30 seconds"). It can be paused and resumed.
//
//  Elapsed time is measured from the start date, not by counting timer
//  ticks, so it stays right even if iOS delays ticks or briefly suspends
//  the app. A silent audio loop keeps the app running in the background;
//  it is restarted after phone calls, Siri and headphone changes.
//

import Foundation
import AVFoundation
import UIKit

final class TimerManager: ObservableObject {

    // MARK: - Settings

    /// How often the time can be spoken, in seconds.
    static let intervalChoices = [15, 30, 60, 300]
    static let defaultInterval = 30
    static let intervalKey = "TimeTell.announceEvery"
    /// A mark this many seconds late (e.g. the app was suspended) is skipped
    /// rather than announcing a time that is already wrong.
    static let lateTolerance = 5
    /// Safety stop so a forgotten timer doesn't run (and drain the battery) forever.
    static let safetyLimit = 12 * 3600

    // MARK: - Published State

    @Published private(set) var elapsed: Int = 0
    @Published private(set) var isTimerRunning: Bool = false
    /// Stopped part-way through a session; Resume carries on from `elapsed`.
    @Published private(set) var isPaused: Bool = false

    /// How often the time is spoken, in seconds. Saved, and can change mid-session.
    @Published var announceEvery: Int {
        didSet {
            if !Self.intervalChoices.contains(announceEvery) { announceEvery = Self.defaultInterval }
            UserDefaults.standard.set(announceEvery, forKey: Self.intervalKey)
            // Count marks in the new unit from here on, so switching from
            // 5 min to 15 s doesn't announce a burst of missed marks.
            lastAnnouncedMark = elapsed / announceEvery
        }
    }

    var minutes: Int { elapsed / 60 }
    var seconds: Int { elapsed % 60 }

    // MARK: - Private

    private let now: () -> Date
    /// Says a phrase out loud. Replaced in tests so nothing plays.
    var speak: (String) -> Void = { _ in }

    private var startDate: Date?
    private var accumulated: TimeInterval = 0
    private var lastAnnouncedMark = 0
    private var ticker: DispatchSourceTimer?

    private let speechSynthesizer = AVSpeechSynthesizer()

    // Silent audio engine — keeps the app running in the background.
    private let audioEngine = AVAudioEngine()
    private let silentNode = AVAudioPlayerNode()
    private var audioEngineReady = false
    private var observers: [NSObjectProtocol] = []

    // MARK: - Init

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
        let saved = UserDefaults.standard.integer(forKey: Self.intervalKey)
        announceEvery = Self.intervalChoices.contains(saved) ? saved : Self.defaultInterval
        speak = { [weak self] text in self?.say(text) }
        observeAudioInterruptions()
    }

    deinit {
        ticker?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: - Public Interface

    func startTimer() {
        guard !isTimerRunning else { return }
        isTimerRunning = true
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

    func pauseTimer() {
        guard isTimerRunning else { return }
        if let startDate { accumulated += now().timeIntervalSince(startDate) }
        startDate = nil
        isTimerRunning = false
        isPaused = true
        ticker?.cancel()
        ticker = nil
        UIApplication.shared.isIdleTimerDisabled = false
        stopKeepAlive()
    }

    func resetTimer() {
        pauseTimer()
        isPaused = false
        accumulated = 0
        lastAnnouncedMark = 0
        elapsed = 0
    }

    // MARK: - Time Logic

    /// Re-reads the clock, updates `elapsed` and speaks when a 30-second mark is crossed.
    func tick() {
        guard isTimerRunning, let startDate else { return }
        let total = Int(accumulated + now().timeIntervalSince(startDate))
        if total != elapsed { elapsed = total }

        let mark = total / announceEvery
        if mark > lastAnnouncedMark {
            lastAnnouncedMark = mark
            let markSeconds = mark * announceEvery
            if total - markSeconds <= Self.lateTolerance,
               let phrase = Self.spokenPhrase(for: markSeconds) {
                speak(phrase)
            }
        }

        if total >= Self.safetyLimit {
            speak("TimeTell stopped after \(Self.safetyLimit / 3600) hours")
            pauseTimer()
            isPaused = false   // the session is over; Start begins a new one
        }
    }

    /// "30 seconds", "1 minute", "2 minutes and 30 seconds", "1 hour, 5 minutes".
    static func spokenPhrase(for totalSeconds: Int) -> String? {
        guard totalSeconds > 0 else { return nil }
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        func unit(_ value: Int, _ name: String) -> String {
            "\(value) \(name)\(value == 1 ? "" : "s")"
        }

        var parts: [String] = []
        if hours > 0 { parts.append(unit(hours, "hour")) }
        if minutes > 0 { parts.append(unit(minutes, "minute")) }
        let main = parts.joined(separator: ", ")

        guard seconds > 0 else { return main }
        let secondsPart = unit(seconds, "second")
        return main.isEmpty ? secondsPart : "\(main) and \(secondsPart)"
    }

    /// "15s", "30s", "1 min", "5 min" for the interval picker.
    static func intervalLabel(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds)s" : "\(seconds / 60) min"
    }

    /// Elapsed time for the display: "07:30", or "1:07:30" after an hour.
    static func displayString(for totalSeconds: Int) -> String {
        let h = totalSeconds / 3600, m = (totalSeconds % 3600) / 60, s = totalSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    // MARK: - Speech

    private func say(_ text: String) {
        guard !speechSynthesizer.isSpeaking else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.englishVoice
        speechSynthesizer.speak(utterance)
    }

    /// The phrases are English, so use an English voice: the phone's own
    /// English variant (en-GB, en-AU, …) if it is set to English, else en-US.
    /// Without this a German phone reads "1 minute" with a German voice.
    private static let englishVoice: AVSpeechSynthesisVoice? = {
        let current = AVSpeechSynthesisVoice.currentLanguageCode()
        let code = current.hasPrefix("en") ? current : "en-US"
        return AVSpeechSynthesisVoice(language: code) ?? AVSpeechSynthesisVoice(language: "en-US")
    }()

    // MARK: - Keep-Alive (silent audio loop)

    private func startKeepAlive() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return }

        if !audioEngineReady {
            audioEngine.attach(silentNode)
            audioEngine.connect(silentNode, to: audioEngine.mainMixerNode, format: format)
            audioEngineReady = true
        }

        let frameCount: AVAudioFrameCount = 44100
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
            print("TimerManager keep-alive error: \(error)")
        }
    }

    private func stopKeepAlive() {
        silentNode.stop()
        audioEngine.stop()
        // The session is left active on purpose: it mixes with other audio, so
        // there is nothing to hand back, and deactivating it would also stop
        // the Chime tab if that is running.
    }

    /// Phone calls, Siri, alarms and headphone changes stop the audio engine,
    /// and with it the background keep-alive. Restart it when they're over.
    private func observeAudioInterruptions() {
        let center = NotificationCenter.default
        let restart: (Notification) -> Void = { [weak self] _ in
            guard let self, self.isTimerRunning, !self.audioEngine.isRunning else { return }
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
