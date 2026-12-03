//
//  IntervalTimerManager.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 16/04/25.
//
//  The interval timer on the Chime tab. Every `intervalSeconds` it plays a
//  chime and says "Interval 3", looping until Stop, or for a set number of
//  rounds ("Round 4", "Last round", "All 8 rounds done"). It can be paused
//  and resumed.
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
    /// Rounds before the session ends by itself; 0 = no limit. Set it before `start()`.
    var totalRounds: Int = 0
    /// Set when a session with rounds ends by itself.
    @Published private(set) var finishedSession: ChimeSessionSummary?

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
    private var chimeBuffers: [ChimeSound: AVAudioPCMBuffer] = [:]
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

    /// Stop pressed: ends the session and says how it went (nil before the first chime).
    @discardableResult
    func end() -> ChimeSessionSummary? {
        let summary = intervalCount > 0
            ? ChimeSessionSummary(chimes: intervalCount, seconds: elapsed, rounds: totalRounds, completed: false)
            : nil
        stop()
        return summary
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
        if totalRounds > 0 && count >= totalRounds {
            finish()
            return
        }
        if count > intervalCount {
            intervalCount = count
            // After a suspension, skip chimes that are already late.
            if total - count * intervalSeconds <= Self.lateTolerance {
                playChime()
                let text = Self.phrase(afterChime: count, rounds: totalRounds)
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

    /// The last round is over: one more chime, "All 8 rounds done", and the
    /// session ends by itself. The audio keeps going a few seconds so the
    /// chime rings out.
    private func finish() {
        let summary = ChimeSessionSummary(chimes: totalRounds, seconds: totalRounds * intervalSeconds,
                                          rounds: totalRounds, completed: true)
        ticker?.cancel()
        ticker = nil
        startDate = nil
        isRunning = false
        isPaused = false
        accumulated = 0
        elapsed = 0
        intervalCount = 0
        secondsRemaining = intervalSeconds
        UIApplication.shared.isIdleTimerDisabled = false

        playChime()
        let text = Self.phrase(afterChime: totalRounds, rounds: totalRounds)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.speak(text) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, !self.isRunning, !self.isPaused else { return }
            self.stopKeepAlive()
        }
        finishedSession = summary
    }

    /// What is said with the chime that ends interval `count`.
    static func phrase(afterChime count: Int, rounds: Int) -> String {
        guard rounds > 0 else { return "Interval \(count)" }
        if count >= rounds { return rounds == 1 ? "Done" : "All \(rounds) rounds done" }
        return count + 1 == rounds ? "Last round" : "Round \(count + 1)"
    }

    /// The line under the clock: the interval or round being counted down.
    var caption: String {
        totalRounds > 0
            ? "Round \(min(intervalCount + 1, totalRounds)) of \(totalRounds)"
            : "Interval \(intervalCount + 1)"
    }

    // MARK: - Sound

    private func ring() {
        let sound = ChimeSound.current()
        if chimeBuffers[sound] == nil { chimeBuffers[sound] = sound.buffer(format: Self.format) }
        guard let buffer = chimeBuffers[sound] else { return }
        if !audioEngine.isRunning { startKeepAlive() }
        chimeNode.stop()
        chimeNode.scheduleBuffer(buffer, at: nil)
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

// MARK: - Session summary

/// How a Chime session went, shown for a few seconds after it ends:
/// "12 chimes · 6:00", "3 of 8 rounds · 1:30" or "All 8 rounds done · 4:00".
struct ChimeSessionSummary: Equatable {
    /// Two sessions that went the same way are still different sessions.
    let id = UUID()
    let chimes: Int
    let seconds: Int
    /// 0 = no limit.
    let rounds: Int
    let completed: Bool

    var text: String {
        let time = Self.duration(seconds)
        if completed {
            return rounds == 1 ? "Done · \(time)" : "All \(rounds) rounds done · \(time)"
        }
        if rounds > 0 { return "\(chimes) of \(rounds) rounds · \(time)" }
        return "\(chimes) \(chimes == 1 ? "chime" : "chimes") · \(time)"
    }

    /// "0:45", "6:00", "1:02:03"
    static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - Chime sounds

/// The chime sounds are synthesized, so the app needs no sound files: a few
/// decaying partials per strike. The bell is free; the others are a
/// Supporter extra. Like the voices, they only change how a chime sounds.
enum ChimeSound: String, CaseIterable, Identifiable {
    case bell, bowl, woodBlock, gong, kalimba, beep

    static let storageKey = "Chime.sound"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .bell:      return "Bell"
        case .bowl:      return "Singing bowl"
        case .woodBlock: return "Wood block"
        case .gong:      return "Soft gong"
        case .kalimba:   return "Kalimba"
        case .beep:      return "Digital beep"
        }
    }

    var details: String {
        switch self {
        case .bell:      return "Bright and clear"
        case .bowl:      return "Long and calm, for meditation"
        case .woodBlock: return "Two short knocks"
        case .gong:      return "Deep and warm"
        case .kalimba:   return "Three rising notes"
        case .beep:      return "Two beeps, like a sports watch"
        }
    }

    var requiresSupporter: Bool { self != .bell }

    /// The sound chosen in Settings, or the bell when it is a Supporter
    /// extra and this person isn't a Supporter (anymore).
    static func current(defaults: UserDefaults = .standard) -> ChimeSound {
        let chosen = ChimeSound(rawValue: defaults.string(forKey: storageKey) ?? "") ?? .bell
        let isSupporter = defaults.bool(forKey: SubscriptionManager.supporterDefaultsKey)
        return chosen.requiresSupporter && !isSupporter ? .bell : chosen
    }

    /// Peak level, kept below full scale so the chime sits gently over music.
    static let peak: Float = 0.6

    // MARK: Recipe

    private typealias Partial = (ratio: Double, amplitude: Double, decay: Double)

    private struct Recipe {
        var fundamental: Double
        var partials: [Partial]
        /// When each strike starts (seconds) and its pitch relative to the fundamental.
        var strikes: [(at: Double, pitch: Double)] = [(0, 1)]
        var attack = 0.005
        /// Each strike is cut off after this long (beeps); nil = rings out.
        var noteLength: Double? = nil
        var duration: Double
        /// Relative to `peak`: pure tones sound louder than rich ones.
        var loudness: Float = 1
    }

    private var recipe: Recipe {
        switch self {
        case .bell:
            return Recipe(fundamental: 660,
                          partials: [(1.0, 1.0, 1.4), (2.0, 0.45, 0.9), (2.76, 0.3, 0.6), (5.4, 0.12, 0.3)],
                          duration: 2.5)
        case .bowl:
            // Two close partials beat slowly, which gives the bowl its shimmer.
            return Recipe(fundamental: 392,
                          partials: [(1.0, 1.0, 3.5), (1.004, 0.7, 3.5), (2.71, 0.4, 2.2), (4.95, 0.18, 1.2)],
                          attack: 0.02, duration: 4.5)
        case .woodBlock:
            return Recipe(fundamental: 820,
                          partials: [(1.0, 1.0, 0.06), (2.4, 0.5, 0.035), (3.9, 0.25, 0.02)],
                          strikes: [(0, 1), (0.2, 1)],
                          attack: 0.001, duration: 0.6, loudness: 0.95)
        case .gong:
            return Recipe(fundamental: 147,
                          partials: [(1.0, 1.0, 3.0), (1.48, 0.55, 2.4), (2.1, 0.45, 1.8),
                                     (2.57, 0.3, 1.3), (3.43, 0.2, 0.9), (4.12, 0.12, 0.6)],
                          attack: 0.03, duration: 4.5)
        case .kalimba:
            return Recipe(fundamental: 784,
                          partials: [(1.0, 1.0, 0.7), (3.02, 0.12, 0.15), (6.3, 0.08, 0.06)],
                          strikes: [(0, 1), (0.14, 1.26), (0.28, 1.5)],
                          attack: 0.002, duration: 1.8)
        case .beep:
            return Recipe(fundamental: 1_000,
                          partials: [(1.0, 1.0, 10), (2.0, 0.05, 10)],
                          strikes: [(0, 1), (0.22, 1)],
                          attack: 0.004, noteLength: 0.11, duration: 0.5, loudness: 0.55)
        }
    }

    var duration: Double { recipe.duration }

    func buffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let recipe = self.recipe
        let sampleRate = format.sampleRate
        let frames = AVAudioFrameCount(recipe.duration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames

        // Short fades so a strike never clicks on or off, and the end is silent.
        let release = min(0.5, recipe.duration * 0.3) * sampleRate
        let gateFade = 0.01
        var loudest: Float = 0
        for i in 0..<Int(frames) {
            let t = Double(i) / sampleRate
            var sample = 0.0
            for strike in recipe.strikes where t >= strike.at {
                let local = t - strike.at
                var envelope = min(1, local / recipe.attack)
                if let length = recipe.noteLength {
                    guard local < length + gateFade else { continue }
                    envelope *= min(1, (length + gateFade - local) / gateFade)
                }
                for p in recipe.partials {
                    sample += envelope * p.amplitude * exp(-local / p.decay)
                        * sin(2 * .pi * recipe.fundamental * strike.pitch * p.ratio * local)
                }
            }
            sample *= min(1, Double(Int(frames) - i) / release)
            channel[i] = Float(sample)
            loudest = max(loudest, abs(channel[i]))
        }
        if loudest > 0 {
            let gain = Self.peak * recipe.loudness / loudest
            for i in 0..<Int(frames) { channel[i] *= gain }
        }
        return buffer
    }
}

/// Plays a chime sound once from Settings, on its own engine so it never
/// disturbs a running session.
enum ChimePreview {
    private static let engine = AVAudioEngine()
    private static let player = AVAudioPlayerNode()
    private static var ready = false
    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    static func play(_ sound: ChimeSound) {
        guard let buffer = sound.buffer(format: format) else { return }
        if !ready {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            ready = true
        }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            if !engine.isRunning { try engine.start() }
        } catch {
            print("ChimePreview error: \(error)")
            return
        }
        player.stop()
        player.scheduleBuffer(buffer, at: nil)
        player.play()
    }

    static func stop() {
        guard ready else { return }
        player.stop()
        engine.stop()
    }
}
