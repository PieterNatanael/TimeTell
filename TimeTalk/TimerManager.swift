//
//  TimerManager.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 15/02/25.
//
//  The talking timer on the TimeTell tab. It tells the time out loud in
//  one of three ways (see TimeTellMode):
//
//  - Stopwatch: how long it has been ("1 minute and 30 seconds").
//  - Countdown: how long is left ("5 minutes left"), then a chime and
//    "Time's up".
//  - Clock: what time it is ("It's 7:45"), on the clock's round marks.
//
//  How often it speaks is the user's choice, kept per mode. Sessions can
//  be paused and resumed.
//
//  Elapsed time is measured from the start date, not by counting timer
//  ticks, so it stays right even if iOS delays ticks or briefly suspends
//  the app. A silent audio loop keeps the app running in the background;
//  it is restarted after phone calls, Siri and headphone changes.
//

import Foundation
import AVFoundation
import UIKit

/// What the TimeTell tab tells.
enum TimeTellMode: String, CaseIterable, Identifiable {
    case stopwatch, countdown, clock

    static let storageKey = "TimeTell.mode"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .stopwatch: return String(localized: "Stopwatch")
        case .countdown: return String(localized: "Countdown")
        case .clock:     return String(localized: "Clock")
        }
    }

    /// Icon on the Mode cap.
    var symbol: String {
        switch self {
        case .stopwatch: return "stopwatch.fill"
        case .countdown: return "hourglass"
        case .clock:     return "clock.fill"
        }
    }

    /// How often the time can be spoken, in seconds. Four per mode, so
    /// they fit the selector on the smallest iPhone.
    var intervalChoices: [Int] {
        switch self {
        case .stopwatch: return [15, 30, 60, 300]
        case .countdown: return [30, 60, 300, 600]
        case .clock:     return [300, 900, 1800, 3600]
        }
    }

    var defaultInterval: Int {
        switch self {
        case .stopwatch: return 30
        case .countdown: return 300
        case .clock:     return 900
        }
    }

    /// Each mode remembers its own interval. The stopwatch keeps the key
    /// from before there were modes.
    var intervalKey: String {
        self == .stopwatch ? "TimeTell.announceEvery" : "TimeTell.announceEvery.\(rawValue)"
    }

    func savedInterval(defaults: UserDefaults = .standard) -> Int {
        let saved = defaults.integer(forKey: intervalKey)
        return intervalChoices.contains(saved) ? saved : defaultInterval
    }
}

final class TimerManager: ObservableObject {

    /// The TimeTell tab's timer. One for the whole app, so Siri and
    /// Shortcuts can start and stop the same session the screen shows.
    static let shared = TimerManager()

    // MARK: - Settings

    static let defaultInterval = TimeTellMode.stopwatch.defaultInterval
    static let intervalKey = TimeTellMode.stopwatch.intervalKey
    /// A mark this many seconds late (e.g. the app was suspended) is skipped
    /// rather than announcing a time that is already wrong.
    static let lateTolerance = 5

    /// Lengths the countdown's Time wheel steps through, in seconds:
    /// every minute up to 10, then coarser, up to 3 hours.
    static let countdownSteps: [Int] = {
        var minutes = Array(1...10) + [12, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60]
        minutes += [75, 90, 105, 120, 150, 180]
        return minutes.map { $0 * 60 }
    }()
    static let defaultCountdown = 15 * 60
    static let countdownKey = "TimeTell.countdown"

    // MARK: - Published State

    @Published private(set) var elapsed: Int = 0
    @Published private(set) var isTimerRunning: Bool = false
    /// Stopped part-way through a session; Resume carries on from `elapsed`.
    @Published private(set) var isPaused: Bool = false
    /// The last session ended by itself (see AutoStop), not by Stop.
    @Published private(set) var stoppedAutomatically = false
    /// The last countdown ran out: the display shows 00:00 until the next
    /// session or a change of the time.
    @Published private(set) var timeIsUp = false

    /// What is told: elapsed time, time left or the time of day. Saved.
    /// It can't change during a session (see `setMode`).
    @Published private(set) var mode: TimeTellMode

    /// How often the time is spoken, in seconds. Saved per mode, and can
    /// change mid-session.
    @Published var announceEvery: Int {
        didSet {
            if !mode.intervalChoices.contains(announceEvery) { announceEvery = mode.defaultInterval }
            UserDefaults.standard.set(announceEvery, forKey: mode.intervalKey)
            // Count marks in the new unit from here on, so switching from
            // 5 min to 15 s doesn't announce a burst of missed marks.
            lastAnnouncedMark = elapsed / announceEvery
            lastClockSlot = Self.clockSlot(for: now(), every: announceEvery, timeZone: timeZone)
        }
    }

    /// Length of a countdown, in seconds. Saved. Set it before Start.
    @Published var countdownSeconds: Int {
        didSet {
            let clamped = min(max(countdownSeconds, Self.countdownSteps[0]), Self.countdownSteps.last!)
            if clamped != countdownSeconds { countdownSeconds = clamped }
            UserDefaults.standard.set(countdownSeconds, forKey: Self.countdownKey)
            // A new length clears the "Time's up" of the last countdown.
            if !isActive && (timeIsUp || elapsed != 0) { resetTimer() }
        }
    }

    var minutes: Int { elapsed / 60 }
    var seconds: Int { elapsed % 60 }

    /// Running or paused.
    var isActive: Bool { isTimerRunning || isPaused }

    /// Seconds left in a countdown (its full length before Start).
    var remaining: Int { max(0, (isActive || timeIsUp ? goal : countdownSeconds) - elapsed) }

    /// Changes the mode. Ignored during a session: a stopwatch can't turn
    /// into a countdown half-way.
    func setMode(_ new: TimeTellMode) {
        guard new != mode, !isActive else { return }
        resetTimer()
        mode = new
        UserDefaults.standard.set(new.rawValue, forKey: TimeTellMode.storageKey)
        announceEvery = new.savedInterval()
    }

    // MARK: - Private

    private let now: () -> Date
    /// Says a phrase out loud. Replaced in tests so nothing plays.
    var speak: (String) -> Void = { _ in }
    /// Rings the chime when a countdown runs out. Replaced in tests.
    var playChime: () -> Void = {}
    /// Runs its block once the chime has rung, so "Time's up" comes after
    /// it. Replaced in tests, where nothing rings.
    var afterChime: (@escaping () -> Void) -> Void = { block in
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: block)
    }
    /// The clock's time zone and 12- or 24-hour style. Replaced in tests.
    var timeZone: TimeZone = .autoupdatingCurrent
    var uses24HourClock: () -> Bool = { TimerManager.phoneUses24HourClock }
    /// Running seconds before a session stops by itself. Read at Start, so
    /// changing it in Settings applies to the next session.
    var autoStopSeconds: () -> Int = { AutoStop.current().limit }
    private var sessionLimit = AutoStop.hardLimit
    private var warned = false

    private var startDate: Date?
    private var accumulated: TimeInterval = 0
    private var lastAnnouncedMark = 0
    /// The clock mark (see `clockSlot`) last spoken or skipped.
    private var lastClockSlot = 0
    /// Length of the running countdown, fixed at Start.
    private var goal = 0
    private var ticker: DispatchSourceTimer?

    private let speechSynthesizer = AVSpeechSynthesizer()

    // Silent audio engine — keeps the app running in the background.
    private let audioEngine = AVAudioEngine()
    private let silentNode = AVAudioPlayerNode()
    private let chimeNode = AVAudioPlayerNode()
    private var chimeBuffers: [ChimeSound: AVAudioPCMBuffer] = [:]
    private var audioEngineReady = false
    private var observers: [NSObjectProtocol] = []

    // MARK: - Init

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
        let defaults = UserDefaults.standard
        let mode = TimeTellMode(rawValue: defaults.string(forKey: TimeTellMode.storageKey) ?? "") ?? .stopwatch
        self.mode = mode
        announceEvery = mode.savedInterval(defaults: defaults)
        let countdown = defaults.integer(forKey: Self.countdownKey)
        countdownSeconds = countdown >= Self.countdownSteps[0] && countdown <= Self.countdownSteps.last!
            ? countdown : Self.defaultCountdown
        speak = { [weak self] text in self?.say(text) }
        playChime = { [weak self] in self?.ring() }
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
        let newSession = !isPaused
        if newSession {
            if timeIsUp || stoppedAutomatically { resetTimer() }
            // A countdown ends at its own time; the others at the auto-stop time.
            goal = countdownSeconds
            sessionLimit = mode == .countdown ? AutoStop.hardLimit : min(autoStopSeconds(), AutoStop.hardLimit)
            warned = false
            stoppedAutomatically = false
            timeIsUp = false
        }
        isTimerRunning = true
        isPaused = false
        startDate = now()
        lastClockSlot = Self.clockSlot(for: now(), every: announceEvery, timeZone: timeZone)
        ScreenAwake.hold(self)
        startKeepAlive()
        // A clock says the time right away: that's what Start asks for.
        if newSession && mode == .clock { speak(clockPhrase(for: now())) }

        // Tick often so the display changes close to the real second boundary;
        // the value itself always comes from the clock.
        let ticker = DispatchSource.makeTimerSource(queue: .main)
        ticker.schedule(deadline: .now() + 0.25, repeating: 0.25, leeway: .milliseconds(50))
        ticker.setEventHandler { [weak self] in self?.tick() }
        ticker.resume()
        self.ticker = ticker
    }

    func pauseTimer() {
        // A clock has nothing to pause: Stop ends it.
        guard isTimerRunning, mode != .clock else { return }
        halt()
        isPaused = true
    }

    /// Stops counting and talking, keeping the time so far.
    private func halt() {
        guard isTimerRunning else { return }
        if let startDate { accumulated += now().timeIntervalSince(startDate) }
        startDate = nil
        isTimerRunning = false
        ticker?.cancel()
        ticker = nil
        ScreenAwake.release(self)
        stopKeepAlive()
    }

    func resetTimer() {
        halt()
        isPaused = false
        accumulated = 0
        lastAnnouncedMark = 0
        elapsed = 0
        stoppedAutomatically = false
        timeIsUp = false
    }

    /// Starts a new session as Siri or a shortcut asks for it: in another
    /// mode or with another countdown length when one is given. A session
    /// that is running makes way for it.
    func startFresh(mode: TimeTellMode? = nil, countdownSeconds: Int? = nil) {
        resetTimer()
        if let mode { setMode(mode) }
        if let countdownSeconds { self.countdownSeconds = countdownSeconds }
        startTimer()
    }

    /// Says the time now, whatever the mode: on a tap or long press of the
    /// clock, or from VoiceOver. Nothing to say on a stopwatch at zero.
    func sayNow() {
        switch mode {
        case .clock:
            speak(clockPhrase(for: now()))
        case .countdown:
            if timeIsUp {
                speak(Self.timeIsUpPhrase)
            } else if let phrase = Self.remainingPhrase(for: remaining) {
                speak(phrase)
            }
        case .stopwatch:
            if let phrase = Self.spokenPhrase(for: elapsed) { speak(phrase) }
        }
    }

    // MARK: - Time Logic

    /// Re-reads the clock, updates `elapsed` and speaks when a mark is crossed.
    func tick() {
        guard isTimerRunning, let startDate else { return }
        let date = now()
        let previous = elapsed
        let total = Int(accumulated + date.timeIntervalSince(startDate))
        if total != elapsed { elapsed = total }

        if mode == .countdown && total >= goal {
            finishCountdown()
            return
        }
        if total >= sessionLimit {
            speak(AutoStop.stoppedPhrase(after: total))
            halt()   // the session is over; Start begins a new one
            stoppedAutomatically = true
            return
        }

        // One utterance per tick: the speaker skips a phrase while talking.
        var phrases: [String] = []
        switch mode {
        case .stopwatch:
            let mark = total / announceEvery
            if mark > lastAnnouncedMark {
                lastAnnouncedMark = mark
                let markSeconds = mark * announceEvery
                if total - markSeconds <= Self.lateTolerance,
                   let phrase = Self.spokenPhrase(for: markSeconds) {
                    phrases.append(phrase)
                }
            }
        case .countdown:
            if let left = Self.countdownMark(from: previous, to: total, goal: goal, every: announceEvery,
                                             tolerance: Self.lateTolerance),
               let phrase = Self.remainingPhrase(for: left) {
                phrases.append(phrase)
            }
        case .clock:
            let slot = Self.clockSlot(for: date, every: announceEvery, timeZone: timeZone)
            if slot > lastClockSlot {
                lastClockSlot = slot
                let mark = Self.clockMark(slot: slot, every: announceEvery, timeZone: timeZone, near: date)
                if date.timeIntervalSince(mark) <= Double(Self.lateTolerance) {
                    phrases.append(clockPhrase(for: mark))
                }
            }
        }
        if let warning = AutoStop.warning(at: total, limit: sessionLimit, alreadyWarned: &warned,
                                          tolerance: Self.lateTolerance) {
            phrases.append(warning)
        }
        if !phrases.isEmpty { speak(phrases.joined(separator: ". ")) }
    }

    /// The countdown has run out: a chime, "Time's up", and the session is
    /// over. The audio keeps going a few seconds so the chime rings out.
    private func finishCountdown() {
        ticker?.cancel()
        ticker = nil
        startDate = nil
        accumulated = 0
        isTimerRunning = false
        isPaused = false
        elapsed = goal
        timeIsUp = true
        ScreenAwake.release(self)

        playChime()
        afterChime { [weak self] in self?.speak(Self.timeIsUpPhrase) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, !self.isActive else { return }
            self.stopKeepAlive()
        }
    }

    // MARK: - Countdown

    static var timeIsUpPhrase: String { String(localized: "Time's up") }

    /// The time left to say when a countdown goes from `previous` to
    /// `total` elapsed seconds: at every round `every` of time left
    /// ("10 minutes left", "5 minutes left"), and always at one minute.
    /// Nil between marks, and for a mark that is already too old.
    static func countdownMark(from previous: Int, to total: Int, goal: Int, every: Int, tolerance: Int) -> Int? {
        guard total > previous, total < goal, every > 0 else { return nil }
        // Marks are counted in time left; `at` is the elapsed second of one.
        var latest: Int?
        let left = (goal - total + every - 1) / every * every   // the round mark just reached or passed
        for mark in [left, 60] where mark > 0 && mark < goal {
            let at = goal - mark
            if at > previous && at <= total { latest = max(latest ?? at, at) }
        }
        guard let latest, total - latest <= tolerance else { return nil }
        return goal - latest
    }

    /// "5 minutes left", "1 minute and 30 seconds left". In the app's other
    /// languages the duration is worded by iOS and the rest by the app.
    static func remainingPhrase(for seconds: Int, language: String = AppLanguage.code) -> String? {
        guard let time = spokenPhrase(for: seconds, language: language) else { return nil }
        return String(localized: "\(time) left")
    }

    // MARK: - Clock

    /// Whether the phone shows 19:45 rather than 7:45 PM.
    static var phoneUses24HourClock: Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .autoupdatingCurrent) ?? ""
        return !format.contains("a")
    }

    /// Which `every`-second stretch of the local day `date` is in. It goes
    /// up by one at each round clock time (7:00, 7:15, 7:30…).
    static func clockSlot(for date: Date, every: Int, timeZone: TimeZone) -> Int {
        let local = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
        return Int((local / Double(max(1, every))).rounded(.down))
    }

    /// The round clock time at which `slot` began.
    static func clockMark(slot: Int, every: Int, timeZone: TimeZone, near date: Date) -> Date {
        Date(timeIntervalSince1970: Double(slot * every) - Double(timeZone.secondsFromGMT(for: date)))
    }

    /// How far `date` is into its stretch, 0…1, for the ring.
    static func clockProgress(at date: Date, every: Int, timeZone: TimeZone) -> Double {
        let local = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
        let length = Double(max(1, every))
        return local.truncatingRemainder(dividingBy: length) / length
    }

    /// "It's 7:45 PM", or "It's 19:45" on a 24-hour phone. The time is
    /// written as the app's language writes it, so its voice reads it right.
    static func clockPhrase(for date: Date, language: String = AppLanguage.code,
                            timeZone: TimeZone = .autoupdatingCurrent, uses24Hour: Bool) -> String {
        let locale = Locale(identifier: language)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: uses24Hour ? "Hmm" : "hmma",
                                                        options: 0, locale: locale)
        return String(localized: "It's \(formatter.string(from: date))")
    }

    func clockPhrase(for date: Date) -> String {
        Self.clockPhrase(for: date, timeZone: timeZone, uses24Hour: uses24HourClock())
    }

    /// The time of day for the display, digits only: "7:45" or "19:45".
    static func clockDisplay(for date: Date, timeZone: TimeZone = .autoupdatingCurrent, uses24Hour: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = uses24Hour ? "HH:mm" : "h:mm"
        return formatter.string(from: date)
    }

    /// "AM" or "PM" in the app's language, or "" on a 24-hour phone.
    static func clockPeriod(for date: Date, language: String = AppLanguage.code,
                            timeZone: TimeZone = .autoupdatingCurrent, uses24Hour: Bool) -> String {
        guard !uses24Hour else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language)
        formatter.timeZone = timeZone
        formatter.dateFormat = "a"
        return formatter.string(from: date)
    }

    /// "8:15 PM" or "20:15", as the app's language writes it: when a
    /// countdown ends, for the display.
    static func clockLabel(for date: Date, language: String = AppLanguage.code,
                           timeZone: TimeZone = .autoupdatingCurrent,
                           uses24Hour: Bool = phoneUses24HourClock) -> String {
        let locale = Locale(identifier: language)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: uses24Hour ? "Hmm" : "hmma",
                                                        options: 0, locale: locale)
        return formatter.string(from: date)
    }

    // MARK: - Phrases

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

    /// "15s", "30s", "1 min", "1h": an interval as in "speaks every 5 min".
    static func intervalLabel(_ seconds: Int) -> String {
        if seconds < 60 { return String(localized: "\(seconds)s") }
        if seconds % 3600 == 0 { return String(localized: "\(seconds / 3600)h") }
        return String(localized: "\(seconds / 60) min")
    }

    /// "15s", "30s", "1m", "5m", "1h": as short as it gets, for the selector.
    static func shortIntervalLabel(_ seconds: Int) -> String {
        // Its own entry in the translations: some languages write seconds
        // shorter here ("15d") than in a sentence ("15 dtk").
        if seconds < 60 { return String(localized: "seconds.short", defaultValue: "\(seconds)s") }
        if seconds % 3600 == 0 { return String(localized: "\(seconds / 3600)h") }
        return String(localized: "\(seconds / 60)m")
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

    /// The chime chosen in Settings, when a countdown runs out.
    private func ring() {
        let sound = ChimeSound.current()
        if chimeBuffers[sound] == nil { chimeBuffers[sound] = sound.buffer(format: Self.format) }
        guard let buffer = chimeBuffers[sound] else { return }
        if !audioEngine.isRunning { startKeepAlive() }
        chimeNode.stop()
        chimeNode.scheduleBuffer(buffer, at: nil)
        chimeNode.play()
    }

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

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
        chimeNode.stop()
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
