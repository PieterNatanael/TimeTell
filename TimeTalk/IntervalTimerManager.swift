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
//  Work & Rest mode alternates two lengths (`intervalSeconds` of work, then
//  `restSeconds` of rest) and says "Rest" and "Work" at each change. One
//  round is a work part plus its rest; the rest after the last round is
//  skipped, so the session ends when the last work part does.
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

    /// The Chime tab's timer. One for the whole app, so Siri and Shortcuts
    /// can stop the session the screen shows.
    static let shared = IntervalTimerManager()

    // MARK: - Settings

    static let minimumInterval = 5
    /// A chime this many seconds late (the app was suspended) is skipped
    /// rather than ringing at the wrong moment.
    static let lateTolerance = 5

    // MARK: - Published State

    @Published private(set) var isRunning = false
    /// Stopped part-way through a session; Resume carries on.
    @Published private(set) var isPaused = false
    /// Length of one interval (the work part in Work & Rest). Set it before `start()`.
    @Published var intervalSeconds: Int = 30 {
        didSet { if !isRunning && !isPaused { secondsRemaining = intervalSeconds } }
    }
    @Published private(set) var secondsRemaining: Int = 30
    /// Rest part in Work & Rest mode; 0 = plain intervals. Set it before `start()`.
    var restSeconds: Int = 0
    /// Chimes so far in this session (parts completed, in Work & Rest).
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
    /// The soft tick that counts in a chime (see ChimeOptions).
    var playTick: () -> Void = {}
    /// The two Chime options from Settings, read as the session runs, so
    /// a change there applies right away.
    var countsIn: () -> Bool = { ChimeOptions.countIn }
    var voiceOn: () -> Bool = { ChimeOptions.voice }
    /// Running seconds before a session stops by itself (see AutoStop).
    /// Read at Start, so a change in Settings applies to the next session.
    var autoStopSeconds: () -> Int = { AutoStop.current().limit }

    // MARK: - Private

    private let now: () -> Date
    private var startDate: Date?
    private var accumulated: TimeInterval = 0
    private var ticker: DispatchSourceTimer?
    private var sessionLimit = AutoStop.hardLimit
    private var warned = false
    /// The elapsed second that last got a count-in tick, so each gets one.
    private var lastTickAt = -1

    private let speech = AVSpeechSynthesizer()

    // One engine plays the silent keep-alive loop, the bell and the ticks.
    private let audioEngine = AVAudioEngine()
    private let silentNode = AVAudioPlayerNode()
    private let chimeNode = AVAudioPlayerNode()
    private let tickNode = AVAudioPlayerNode()
    private var audioEngineReady = false
    private var chimeBuffers: [ChimeSound: AVAudioPCMBuffer] = [:]
    private lazy var tickBuffer = ChimeSound.tickBuffer(format: Self.format)
    private var observers: [NSObjectProtocol] = []

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    // MARK: - Init

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
        playChime = { [weak self] in self?.ring() }
        playTick = { [weak self] in self?.tock() }
        speak = { [weak self] text in self?.say(text) }
        observeAudioInterruptions()
    }

    deinit {
        ScreenAwake.release(self)
        ticker?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: - Public Interface

    /// Starts a new session from zero.
    func start() {
        guard !isRunning, intervalSeconds >= Self.minimumInterval,
              restSeconds == 0 || restSeconds >= Self.minimumInterval else { return }
        stop()
        sessionLimit = min(autoStopSeconds(), AutoStop.hardLimit)
        warned = false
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
        ScreenAwake.release(self)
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
            ? ChimeSessionSummary(chimes: plan.roundsDone(afterParts: intervalCount), seconds: elapsed,
                                  rounds: totalRounds, completed: false, workRest: plan.isWorkRest)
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
        lastTickAt = -1
        secondsRemaining = intervalSeconds
    }

    // MARK: - Time Logic

    private func run() {
        isRunning = true
        isPaused = false
        startDate = now()
        ScreenAwake.hold(self)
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

        let plan = self.plan
        if totalRounds > 0 && total >= plan.seconds(forRounds: totalRounds) {
            finish()
            return
        }
        if total >= sessionLimit {
            autoStop(after: total)
            return
        }
        let position = plan.position(at: total)
        if position.remaining != secondsRemaining { secondsRemaining = position.remaining }

        // Count in the chime: a soft tick on each of its last seconds.
        if total != lastTickAt, ChimeOptions.ticks(remaining: position.remaining, partLength: position.length),
           countsIn() {
            lastTickAt = total
            playTick()
        }

        let count = position.partsDone
        var phrases: [String] = []
        var chimed = false
        if count > intervalCount {
            intervalCount = count
            // After a suspension, skip chimes that are already late.
            if position.length - position.remaining <= Self.lateTolerance {
                playChime()
                chimed = true
                phrases.append(Self.phrase(afterChime: count, rounds: totalRounds, workRest: plan.isWorkRest))
            }
        }
        if let warning = AutoStop.warning(at: total, limit: sessionLimit, alreadyWarned: &warned,
                                          tolerance: Self.lateTolerance) {
            phrases.append(warning)
        }
        // With the voice off, the chime does all the telling.
        guard !phrases.isEmpty, voiceOn() else { return }
        let text = phrases.joined(separator: ". ")
        if chimed {
            // Speak once the chime has rung.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                guard let self, self.isRunning else { return }
                self.speak(text)
            }
        } else {
            speak(text)
        }
    }

    /// The last round is over: one more chime, "All 8 rounds done", and the
    /// session ends by itself.
    private func finish() {
        let lastPart = plan.isWorkRest ? totalRounds * 2 - 1 : totalRounds
        end(with: ChimeSessionSummary(chimes: totalRounds, seconds: plan.seconds(forRounds: totalRounds),
                                      rounds: totalRounds, completed: true, workRest: plan.isWorkRest),
            saying: Self.phrase(afterChime: lastPart, rounds: totalRounds, workRest: plan.isWorkRest))
    }

    /// The auto-stop time (Settings) is reached: "Stopped after 2 hours".
    private func autoStop(after total: Int) {
        end(with: ChimeSessionSummary(chimes: plan.roundsDone(afterParts: intervalCount), seconds: total,
                                      rounds: totalRounds, completed: false, workRest: plan.isWorkRest,
                                      autoStopped: true),
            saying: AutoStop.stoppedPhrase(after: total))
    }

    /// Ends a session that stopped by itself: a last chime, then the phrase.
    /// The audio keeps going a few seconds so the chime rings out.
    private func end(with summary: ChimeSessionSummary, saying text: String) {
        ticker?.cancel()
        ticker = nil
        startDate = nil
        isRunning = false
        isPaused = false
        accumulated = 0
        elapsed = 0
        intervalCount = 0
        lastTickAt = -1
        secondsRemaining = intervalSeconds
        ScreenAwake.release(self)

        playChime()
        if voiceOn() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.speak(text) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, !self.isRunning, !self.isPaused else { return }
            self.stopKeepAlive()
        }
        finishedSession = summary
    }

    /// What is said with the chime that ends part `count` (an interval, or
    /// a work or rest part). The chime ending the session says the last line.
    static func phrase(afterChime count: Int, rounds: Int, workRest: Bool = false) -> String {
        let finished = rounds == 1 ? String(localized: "Done") : String(localized: "All \(rounds) rounds done")
        guard workRest else {
            guard rounds > 0 else { return String(localized: "Interval \(count)") }
            if count >= rounds { return finished }
            return count + 1 == rounds ? String(localized: "Last round") : String(localized: "Round \(count + 1)")
        }
        // Odd parts are work: after one, rest starts (or the session ends).
        if count % 2 == 1 {
            return rounds > 0 && (count + 1) / 2 >= rounds ? finished : String(localized: "Rest")
        }
        guard rounds > 0 else { return String(localized: "Work") }
        let next = count / 2 + 1
        return next == rounds ? String(localized: "Last round") : String(localized: "Round \(next)")
    }

    var plan: ChimePlan { ChimePlan(work: intervalSeconds, rest: restSeconds) }

    /// Resting right now (Work & Rest mode only).
    var isResting: Bool { plan.isWorkRest && intervalCount % 2 == 1 }

    /// Length of the part being counted down, for the ring.
    var currentPartLength: Int { isResting ? restSeconds : intervalSeconds }

    /// The line under the clock: the interval or round being counted down.
    var caption: String {
        guard plan.isWorkRest else {
            return totalRounds > 0
                ? String(localized: "Round \(min(intervalCount + 1, totalRounds)) of \(totalRounds)")
                : String(localized: "Interval \(intervalCount + 1)")
        }
        let round = intervalCount / 2 + 1
        let part = isResting ? String(localized: "Rest") : String(localized: "Work")
        return totalRounds > 0
            ? String(localized: "\(part) · Round \(min(round, totalRounds)) of \(totalRounds)")
            : String(localized: "\(part) · Round \(round)")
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

    private func tock() {
        guard let tickBuffer, audioEngine.isRunning else { return }
        tickNode.stop()
        tickNode.scheduleBuffer(tickBuffer, at: nil)
        tickNode.play()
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
            audioEngine.attach(tickNode)
            audioEngine.connect(silentNode, to: audioEngine.mainMixerNode, format: format)
            audioEngine.connect(chimeNode, to: audioEngine.mainMixerNode, format: format)
            audioEngine.connect(tickNode, to: audioEngine.mainMixerNode, format: format)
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
        tickNode.stop()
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

// MARK: - Plan

/// The lengths of a session: plain intervals (`rest` = 0) or work and rest
/// parts taking turns.
struct ChimePlan: Equatable {
    var work: Int
    var rest: Int = 0

    var isWorkRest: Bool { rest > 0 }

    /// Parts completed after `total` seconds, and the current part's length
    /// and seconds left (a full part right at a boundary, never 0).
    func position(at total: Int) -> (partsDone: Int, length: Int, remaining: Int) {
        guard isWorkRest else {
            return (total / work, work, work - total % work)
        }
        let cycle = work + rest
        let within = total % cycle
        let cycles = total / cycle
        return within < work
            ? (cycles * 2, work, work - within)
            : (cycles * 2 + 1, rest, cycle - within)
    }

    /// Rounds finished after `parts` parts: a round counts once its work is done.
    func roundsDone(afterParts parts: Int) -> Int {
        isWorkRest ? (parts + 1) / 2 : parts
    }

    /// How long `rounds` rounds take. The rest after the last one is skipped.
    func seconds(forRounds rounds: Int) -> Int {
        isWorkRest ? rounds * (work + rest) - rest : rounds * work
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
    /// Work & Rest: `chimes` counts rounds, not chimes.
    var workRest = false
    /// Ended by the auto-stop time in Settings.
    var autoStopped = false

    var text: String {
        let time = Self.duration(seconds)
        if autoStopped { return String(localized: "Stopped after \(time)") }
        if completed {
            return rounds == 1 ? String(localized: "Done · \(time)") : String(localized: "All \(rounds) rounds done · \(time)")
        }
        if rounds > 0 { return String(localized: "\(chimes) of \(rounds) rounds · \(time)") }
        if workRest { return String(localized: "\(chimes) rounds") + " · \(time)" }
        return String(localized: "\(chimes) chimes") + " · \(time)"
    }

    /// "0:45", "6:00", "1:02:03"
    static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - Chime options

/// Two choices for the Chime tab, set in Settings. Both are for everyone.
enum ChimeOptions {
    static let countInKey = "Chime.countIn"
    static let voiceKey = "Chime.voice"

    /// Ticks this many seconds before each chime: "tick, tick, tick, ding".
    static let countInSeconds = 3
    /// Shorter parts get no ticks: they would tick nearly all the time.
    static let shortestCountedPart = 10

    /// Tick the last three seconds before each chime. Off unless chosen.
    static var countIn: Bool { UserDefaults.standard.bool(forKey: countInKey) }
    /// Say "Round 2", "Rest", "All 8 rounds done" with the chime. On
    /// unless switched off, for people who only want the chime.
    static var voice: Bool { UserDefaults.standard.object(forKey: voiceKey) as? Bool ?? true }

    /// Whether a second with `remaining` seconds left in its part gets a tick.
    static func ticks(remaining: Int, partLength: Int) -> Bool {
        partLength >= shortestCountedPart && (1...countInSeconds).contains(remaining)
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
        case .bell:      return String(localized: "Bell")
        case .bowl:      return String(localized: "Singing bowl")
        case .woodBlock: return String(localized: "Wood block")
        case .gong:      return String(localized: "Soft gong")
        case .kalimba:   return String(localized: "Kalimba")
        case .beep:      return String(localized: "Digital beep")
        }
    }

    var details: String {
        switch self {
        case .bell:      return String(localized: "Bright and clear")
        case .bowl:      return String(localized: "Long and calm, for meditation")
        case .woodBlock: return String(localized: "Two short knocks")
        case .gong:      return String(localized: "Deep and warm")
        case .kalimba:   return String(localized: "Three rising notes")
        case .beep:      return String(localized: "Two beeps, like a sports watch")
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
        Self.render(recipe, format: format)
    }

    /// The soft tick that counts in a chime (see ChimeOptions): one short
    /// knock, well below the chime so it never startles.
    static func tickBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        render(Recipe(fundamental: 1_150,
                      partials: [(1.0, 1.0, 0.028), (2.3, 0.35, 0.014)],
                      attack: 0.001, duration: 0.16, loudness: 0.45),
               format: format)
    }

    private static func render(_ recipe: Recipe, format: AVAudioFormat) -> AVAudioPCMBuffer? {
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
            let gain = peak * recipe.loudness / loudest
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
