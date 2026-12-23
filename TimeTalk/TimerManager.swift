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
    static let intervalChoices = [15, 30, 60]
    static let defaultInterval = 30
    static let intervalKey = "TimeTell.announceEvery"
    /// A mark this many seconds late (e.g. the app was suspended) is skipped
    /// rather than announcing a time that is already wrong.
    static let lateTolerance = 5

    // MARK: - Published State

    @Published private(set) var elapsed: Int = 0
    @Published private(set) var isTimerRunning: Bool = false
    /// Stopped part-way through a session; Resume carries on from `elapsed`.
    @Published private(set) var isPaused: Bool = false
    /// The last session ended by itself (see AutoStop), not by Stop.
    @Published private(set) var stoppedAutomatically = false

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
    /// Running seconds before a session stops by itself. Read at Start, so
    /// changing it in Settings applies to the next session.
    var autoStopSeconds: () -> Int = { AutoStop.current().limit }
    private var sessionLimit = AutoStop.hardLimit
    private var warned = false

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
        ScreenAwake.release(self)
        ticker?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: - Public Interface

    func startTimer() {
        guard !isTimerRunning else { return }
        if !isPaused {   // a new session, not a resume
            sessionLimit = min(autoStopSeconds(), AutoStop.hardLimit)
            warned = false
            stoppedAutomatically = false
        }
        isTimerRunning = true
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

    func pauseTimer() {
        guard isTimerRunning else { return }
        if let startDate { accumulated += now().timeIntervalSince(startDate) }
        startDate = nil
        isTimerRunning = false
        isPaused = true
        ticker?.cancel()
        ticker = nil
        ScreenAwake.release(self)
        stopKeepAlive()
    }

    func resetTimer() {
        pauseTimer()
        isPaused = false
        accumulated = 0
        lastAnnouncedMark = 0
        elapsed = 0
        stoppedAutomatically = false
    }

    // MARK: - Time Logic

    /// Re-reads the clock, updates `elapsed` and speaks when a 30-second mark is crossed.
    func tick() {
        guard isTimerRunning, let startDate else { return }
        let total = Int(accumulated + now().timeIntervalSince(startDate))
        if total != elapsed { elapsed = total }

        if total >= sessionLimit {
            speak(AutoStop.stoppedPhrase(after: total))
            pauseTimer()
            isPaused = false   // the session is over; Start begins a new one
            stoppedAutomatically = true
            return
        }

        // One utterance per tick: the speaker skips a phrase while talking.
        var phrases: [String] = []
        let mark = total / announceEvery
        if mark > lastAnnouncedMark {
            lastAnnouncedMark = mark
            let markSeconds = mark * announceEvery
            if total - markSeconds <= Self.lateTolerance,
               let phrase = Self.spokenPhrase(for: markSeconds) {
                phrases.append(phrase)
            }
        }
        if let warning = AutoStop.warning(at: total, limit: sessionLimit, alreadyWarned: &warned,
                                          tolerance: Self.lateTolerance) {
            phrases.append(warning)
        }
        if !phrases.isEmpty { speak(phrases.joined(separator: ". ")) }
    }

    /// "30 seconds", "1 minute", "2 minutes and 30 seconds", "1 hour, 5 minutes".
    /// In the app's other languages, as iOS words a duration there.
    static func spokenPhrase(for totalSeconds: Int, language: String = AppLanguage.code) -> String? {
        guard totalSeconds > 0 else { return nil }
        if AppLanguage.base(of: language) != "en" {
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = Locale(identifier: language)
            let formatter = DateComponentsFormatter()
            formatter.calendar = calendar
            formatter.unitsStyle = .full
            formatter.allowedUnits = [.hour, .minute, .second]
            formatter.zeroFormattingBehavior = .dropAll
            return formatter.string(from: TimeInterval(totalSeconds))
        }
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

    /// "15s", "30s", "1 min" for the interval picker.
    static func intervalLabel(_ seconds: Int) -> String {
        seconds < 60 ? String(localized: "\(seconds)s") : String(localized: "\(seconds / 60) min")
    }

    /// Elapsed time for the display: "07:30", or "1:07:30" after an hour.
    static func displayString(for totalSeconds: Int) -> String {
        let h = totalSeconds / 3600, m = (totalSeconds % 3600) / 60, s = totalSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    // MARK: - Speech

    private func say(_ text: String) {
        guard !speechSynthesizer.isSpeaking else { return }
        // Speed and voice come from Settings (see SpeechVoice in Extras.swift).
        speechSynthesizer.speak(SpeechVoice.utterance(text))
    }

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

// MARK: - Auto-stop

/// How long a session may run before it stops by itself, on both the
/// TimeTell and Chime tabs. Free for everyone: it saves battery when a
/// timer is forgotten. Pauses don't count. A minute before, the voice says
/// "Stopping in 1 minute". Off still stops after 12 hours.
enum AutoStop: Int, CaseIterable, Identifiable {
    case thirtyMinutes = 1800
    case oneHour = 3600
    case twoHours = 7200
    case fourHours = 14_400
    case off = 0

    static let storageKey = "AutoStop.seconds"
    static let defaultChoice = AutoStop.twoHours
    /// The most a session can run, whatever the setting.
    static let hardLimit = 12 * 3600
    /// The warning comes this many seconds before the stop.
    static let warningLead = 60
    static let warningPhrase = String(localized: "Stopping in 1 minute")

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .thirtyMinutes: return String(localized: "30 minutes")
        case .oneHour:       return String(localized: "1 hour")
        case .twoHours:      return String(localized: "2 hours")
        case .fourHours:     return String(localized: "4 hours")
        case .off:           return String(localized: "Off")
        }
    }

    /// "30m", "1h", … for the auto-stop key.
    var shortName: String {
        switch self {
        case .thirtyMinutes: return String(localized: "30m")
        case .oneHour:       return String(localized: "1h")
        case .twoHours:      return String(localized: "2h")
        case .fourHours:     return String(localized: "4h")
        case .off:           return String(localized: "Off")
        }
    }

    /// Running seconds before a session stops.
    var limit: Int { self == .off ? Self.hardLimit : rawValue }

    static func current(defaults: UserDefaults = .standard) -> AutoStop {
        guard let saved = defaults.object(forKey: storageKey) as? Int else { return defaultChoice }
        return AutoStop(rawValue: saved) ?? defaultChoice
    }

    /// "Stopped after 2 hours"
    static func stoppedPhrase(after seconds: Int) -> String {
        String(localized: "Stopped after \(TimerManager.spokenPhrase(for: max(60, seconds / 60 * 60)) ?? "")")
    }

    /// The warning, once per session, when `total` reaches a minute before
    /// the limit (skipped if the app was suspended past that moment).
    static func warning(at total: Int, limit: Int, alreadyWarned: inout Bool, tolerance: Int) -> String? {
        let warnAt = limit - warningLead
        guard !alreadyWarned, total >= warnAt else { return nil }
        alreadyWarned = true
        return total - warnAt <= tolerance ? warningPhrase : nil
    }
}

// MARK: - Keep screen on

/// Keeps the phone from auto-locking while a TimeTell or Chime session runs,
/// if "Keep screen on" is on in Settings (the default). The time is heard
/// either way: the timers keep running with the screen off.
enum ScreenAwake {
    static let storageKey = "KeepScreenOn"
    /// Replaced in tests.
    static var defaults: UserDefaults = .standard

    /// Running sessions; the screen stays on while there is at least one,
    /// so stopping one timer doesn't let the phone lock under the other.
    private static var holders = Set<ObjectIdentifier>()

    static var isEnabled: Bool { defaults.object(forKey: storageKey) as? Bool ?? true }
    static var isHeld: Bool { !holders.isEmpty }

    static func hold(_ owner: AnyObject) {
        holders.insert(ObjectIdentifier(owner))
        update()
    }

    static func release(_ owner: AnyObject) {
        holders.remove(ObjectIdentifier(owner))
        update()
    }

    /// Applies the setting now, also when it changes mid-session.
    static func update() {
        let keepOn = isHeld && isEnabled
        if UIApplication.shared.isIdleTimerDisabled != keepOn {
            UIApplication.shared.isIdleTimerDisabled = keepOn
        }
    }
}

// MARK: - Language

/// The language the app is showing: one of its translations, or English.
/// The spoken phrases are in it, so the voice has to be too.
enum AppLanguage {
    static let code = Bundle.main.preferredLocalizations.first ?? "en"

    /// "pt" for "pt-BR", "zh" for "zh-Hans".
    static func base(of code: String) -> String {
        String(code.prefix { $0 != "-" && $0 != "_" })
    }
}
