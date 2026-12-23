//
//  TimerManagerTests.swift
//  Time TellTests
//
//  The TimeTell tab's talking timer (stopwatch, countdown and clock),
//  driven by a fake clock and a fake speaker so the tests run instantly
//  and nothing plays out loud.
//

import XCTest
@testable import Time_Tell

final class TimerManagerTests: XCTestCase {

    private var clock = Date(timeIntervalSince1970: 1_000_000)
    private var spoken: [String] = []
    private var chimes = 0
    private var timer: TimerManager!
    private let utc = TimeZone(secondsFromGMT: 0)!

    override func setUp() {
        super.setUp()
        clock = Date(timeIntervalSince1970: 1_000_000)   // 13:46:40 UTC
        spoken = []
        chimes = 0
        forgetSavedChoices()
        timer = TimerManager(now: { [unowned self] in self.clock })
        timer.speak = { [unowned self] in self.spoken.append($0) }
        timer.playChime = { [unowned self] in self.chimes += 1 }
        timer.afterChime = { $0() }
        timer.timeZone = utc
        timer.uses24HourClock = { true }
        timer.autoStopSeconds = { AutoStop.hardLimit }
        timer.announceEvery = TimerManager.defaultInterval
    }

    override func tearDown() {
        timer.resetTimer()
        timer = nil
        forgetSavedChoices()
        super.tearDown()
    }

    /// Every test starts as a fresh install: stopwatch, default intervals.
    private func forgetSavedChoices() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: TimeTellMode.storageKey)
        defaults.removeObject(forKey: TimerManager.countdownKey)
        TimeTellMode.allCases.forEach { defaults.removeObject(forKey: $0.intervalKey) }
    }

    private func advance(_ seconds: TimeInterval) {
        clock += seconds
        timer.tick()
    }

    // MARK: - Spoken phrases

    func testSpokenPhrases() {
        XCTAssertNil(TimerManager.spokenPhrase(for: 0))
        XCTAssertEqual(TimerManager.spokenPhrase(for: 30), "30 seconds")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 60), "1 minute")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 90), "1 minute and 30 seconds")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 150), "2 minutes and 30 seconds")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 3600), "1 hour")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 3630), "1 hour and 30 seconds")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 3660), "1 hour, 1 minute")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 7290), "2 hours, 1 minute and 30 seconds")
    }

    func testDisplayString() {
        XCTAssertEqual(TimerManager.displayString(for: 0), "00:00")
        XCTAssertEqual(TimerManager.displayString(for: 450), "07:30")
        XCTAssertEqual(TimerManager.displayString(for: 3599), "59:59")
        XCTAssertEqual(TimerManager.displayString(for: 4050), "1:07:30")
    }

    // MARK: - Clock

    func testElapsedComesFromTheClock() {
        timer.startTimer()
        advance(29.6)
        XCTAssertEqual(timer.elapsed, 29)
        XCTAssertTrue(spoken.isEmpty)

        advance(0.5)
        XCTAssertEqual(timer.elapsed, 30)
        XCTAssertEqual(spoken, ["30 seconds"])
    }

    /// Ticks can arrive late or not at all; the time must still be right.
    func testMissedTicksDoNotSlowTheClock() {
        timer.startTimer()
        advance(61)
        XCTAssertEqual(timer.elapsed, 61)
        XCTAssertEqual(spoken, ["1 minute"], "only the latest mark is spoken")
    }

    /// After the app was suspended, don't announce a time that is already wrong.
    func testStaleMarkIsNotSpoken() {
        timer.startTimer()
        advance(80)
        XCTAssertEqual(timer.elapsed, 80)
        XCTAssertTrue(spoken.isEmpty, "the 60-second mark is 20 seconds old")

        advance(10)
        XCTAssertEqual(spoken, ["1 minute and 30 seconds"])
    }

    /// The old timer stopped silently at 60:00.
    func testKeepsRunningPastOneHour() {
        timer.startTimer()
        for _ in 0..<121 { advance(30) }
        XCTAssertTrue(timer.isTimerRunning)
        XCTAssertEqual(timer.elapsed, 3630)
        XCTAssertEqual(spoken.last, "1 hour and 30 seconds")
    }

    func testSafetyStopAfterTwelveHours() {
        timer.startTimer()
        advance(TimeInterval(AutoStop.hardLimit))
        XCTAssertFalse(timer.isTimerRunning)
        XCTAssertEqual(spoken.last, "Stopped after 12 hours")
    }

    // MARK: - Auto-stop

    func testAutoStopWarnsAMinuteBeforeAndStops() {
        timer.autoStopSeconds = { AutoStop.twoHours.limit }
        timer.startTimer()
        advance(7140)   // 1:59:00, also a mark
        XCTAssertEqual(spoken.last, "1 hour, 59 minutes. Stopping in 1 minute",
                       "one utterance, so the warning isn't skipped while the time is spoken")
        XCTAssertTrue(timer.isTimerRunning)

        advance(60)
        XCTAssertFalse(timer.isTimerRunning)
        XCTAssertFalse(timer.isPaused)
        XCTAssertTrue(timer.stoppedAutomatically)
        XCTAssertEqual(spoken.last, "Stopped after 2 hours", "not \"2 hours\" said twice")
        XCTAssertEqual(timer.elapsed, 7200)

        timer.resetTimer()
        XCTAssertFalse(timer.stoppedAutomatically)
    }

    func testAutoStopDoesNotCountPauses() {
        timer.autoStopSeconds = { AutoStop.thirtyMinutes.limit }
        timer.startTimer()
        advance(1000)
        timer.pauseTimer()
        clock += 3600
        timer.startTimer()   // resume keeps the same limit
        advance(700)
        XCTAssertTrue(timer.isTimerRunning)
        advance(100)
        XCTAssertFalse(timer.isTimerRunning)
    }

    func testAutoStopSettingAppliesToTheNextSession() {
        var limit = AutoStop.oneHour.limit
        timer.autoStopSeconds = { limit }
        timer.startTimer()
        limit = AutoStop.thirtyMinutes.limit   // changed in Settings mid-session
        advance(1900)
        XCTAssertTrue(timer.isTimerRunning)
        advance(1700)
        XCTAssertFalse(timer.isTimerRunning)
    }

    func testAutoStopChoices() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TimerManagerTests.autoStop"))
        defaults.removePersistentDomain(forName: "TimerManagerTests.autoStop")
        XCTAssertEqual(AutoStop.current(defaults: defaults), .twoHours, "2 hours by default")
        defaults.set(0, forKey: AutoStop.storageKey)
        XCTAssertEqual(AutoStop.current(defaults: defaults), .off)
        XCTAssertEqual(AutoStop.off.limit, 12 * 3600, "Off still stops after 12 hours")
        XCTAssertEqual(AutoStop.allCases.map(\.name), ["30 minutes", "1 hour", "2 hours", "4 hours", "Off"])
        XCTAssertEqual(AutoStop.stoppedPhrase(after: 1830), "Stopped after 30 minutes")
        defaults.removePersistentDomain(forName: "TimerManagerTests.autoStop")
    }

    func testPauseKeepsTimeAndResetClearsIt() {
        timer.startTimer()
        advance(45)
        timer.pauseTimer()
        clock += 600   // time while paused doesn't count
        timer.startTimer()
        advance(15)
        XCTAssertEqual(timer.elapsed, 60)

        timer.resetTimer()
        XCTAssertEqual(timer.elapsed, 0)
        XCTAssertFalse(timer.isTimerRunning)
        XCTAssertFalse(timer.isPaused)
    }

    // MARK: - Pause

    func testPauseAndResumeStates() {
        XCTAssertFalse(timer.isPaused)
        timer.startTimer()
        advance(20)
        timer.pauseTimer()
        XCTAssertTrue(timer.isPaused)
        XCTAssertFalse(timer.isTimerRunning)
        XCTAssertEqual(timer.elapsed, 20)

        timer.startTimer()
        XCTAssertFalse(timer.isPaused)
        advance(10)
        XCTAssertEqual(spoken, ["30 seconds"], "the mark after a resume is still spoken")
    }

    func testSafetyStopEndsTheSessionRatherThanPausing() {
        timer.startTimer()
        advance(TimeInterval(AutoStop.hardLimit))
        XCTAssertFalse(timer.isPaused)
    }

    // MARK: - Interval choice

    func testFifteenSecondInterval() {
        timer.announceEvery = 15
        timer.startTimer()
        advance(15); advance(15); advance(15)
        XCTAssertEqual(spoken, ["15 seconds", "30 seconds", "45 seconds"])
    }

    func testOneMinuteIntervalStaysQuietInBetween() {
        timer.announceEvery = 60
        timer.startTimer()
        for _ in 0..<3 { advance(15) }
        XCTAssertTrue(spoken.isEmpty)
        advance(15)
        XCTAssertEqual(spoken, ["1 minute"])
    }

    /// Going from 1 min to 15 s mid-session must not announce every missed mark.
    func testChangingIntervalMidSessionDoesNotBurst() {
        timer.announceEvery = 60
        timer.startTimer()
        advance(50)
        timer.announceEvery = 15
        advance(1)
        XCTAssertTrue(spoken.isEmpty)
        advance(9)   // 60 = 4 × 15
        XCTAssertEqual(spoken, ["1 minute"])
    }

    /// 5 min is a choice again; a value that never was one gets the default.
    func testSavedIntervalIsUsedOnlyIfItIsAChoice() {
        UserDefaults.standard.set(300, forKey: TimerManager.intervalKey)
        XCTAssertEqual(TimerManager().announceEvery, 300)
        UserDefaults.standard.set(45, forKey: TimerManager.intervalKey)
        XCTAssertEqual(TimerManager().announceEvery, TimerManager.defaultInterval)
    }

    func testIntervalIsSavedAndInvalidValuesFallBack() {
        timer.announceEvery = 60
        XCTAssertEqual(TimerManager().announceEvery, 60)

        timer.announceEvery = 7
        XCTAssertEqual(timer.announceEvery, TimerManager.defaultInterval)
    }

    func testIntervalLabels() {
        XCTAssertEqual(TimeTellMode.stopwatch.intervalChoices.map(TimerManager.intervalLabel),
                       ["15s", "30s", "1 min", "5 min"])
        XCTAssertEqual(TimeTellMode.stopwatch.intervalChoices.map(TimerManager.shortIntervalLabel),
                       ["15s", "30s", "1m", "5m"])
        XCTAssertEqual(TimeTellMode.countdown.intervalChoices.map(TimerManager.shortIntervalLabel),
                       ["30s", "1m", "5m", "10m"])
        XCTAssertEqual(TimeTellMode.clock.intervalChoices.map(TimerManager.shortIntervalLabel),
                       ["5m", "15m", "30m", "1h"])
        XCTAssertEqual(TimerManager.intervalLabel(3600), "1h")
        // Four choices per mode: that is what fits the selector on an iPhone SE.
        XCTAssertTrue(TimeTellMode.allCases.allSatisfy { $0.intervalChoices.count == 4 })
        XCTAssertTrue(TimeTellMode.allCases.allSatisfy { $0.intervalChoices.contains($0.defaultInterval) })
    }

    // MARK: - Modes

    func testStopwatchIsTheModeUntilAnotherIsChosen() {
        XCTAssertEqual(timer.mode, .stopwatch)
        timer.setMode(.clock)
        XCTAssertEqual(TimerManager().mode, .clock, "the mode is saved")
    }

    func testEachModeKeepsItsOwnInterval() {
        timer.announceEvery = 15
        timer.setMode(.clock)
        XCTAssertEqual(timer.announceEvery, 900, "a clock starts on every 15 minutes")
        timer.announceEvery = 3600
        timer.setMode(.countdown)
        XCTAssertEqual(timer.announceEvery, 300)
        timer.setMode(.clock)
        XCTAssertEqual(timer.announceEvery, 3600)
        timer.setMode(.stopwatch)
        XCTAssertEqual(timer.announceEvery, 15)
        timer.announceEvery = 900   // a clock's choice, not a stopwatch's
        XCTAssertEqual(timer.announceEvery, TimerManager.defaultInterval)
    }

    func testModeCannotChangeDuringASession() {
        timer.startTimer()
        timer.setMode(.countdown)
        XCTAssertEqual(timer.mode, .stopwatch)
        timer.pauseTimer()
        timer.setMode(.countdown)
        XCTAssertEqual(timer.mode, .stopwatch)
        timer.resetTimer()
        timer.setMode(.countdown)
        XCTAssertEqual(timer.mode, .countdown)
    }

    // MARK: - Countdown

    private func startCountdown(_ seconds: Int, every: Int) {
        timer.setMode(.countdown)
        timer.countdownSeconds = seconds
        timer.announceEvery = every
        timer.startTimer()
    }

    func testCountdownSaysTheTimeLeftThenChimesAndSaysTimeIsUp() {
        startCountdown(600, every: 300)
        XCTAssertEqual(timer.remaining, 600)
        advance(299)
        XCTAssertEqual(timer.remaining, 301)
        XCTAssertTrue(spoken.isEmpty)

        advance(1)
        XCTAssertEqual(spoken, ["5 minutes left"])
        advance(239)
        XCTAssertEqual(spoken.count, 1)
        advance(1)
        XCTAssertEqual(spoken, ["5 minutes left", "1 minute left"], "one minute left is always said")
        XCTAssertEqual(chimes, 0)

        advance(60)
        XCTAssertEqual(chimes, 1)
        XCTAssertEqual(spoken.last, "Time's up")
        XCTAssertTrue(timer.timeIsUp)
        XCTAssertFalse(timer.isActive)
        XCTAssertEqual(timer.remaining, 0)
        XCTAssertEqual(timer.elapsed, 600, "the session's length, for the thank-you moments")
    }

    func testCountdownSaysARoundMinuteOnlyOnce() {
        startCountdown(120, every: 60)
        advance(60)
        XCTAssertEqual(spoken, ["1 minute left"])
        advance(30)
        XCTAssertEqual(spoken, ["1 minute left"])
    }

    func testCountdownEverySecondsChoice() {
        startCountdown(60, every: 30)
        advance(30)
        XCTAssertEqual(spoken, ["30 seconds left"])
    }

    func testCountdownSkipsATimeLeftThatIsAlreadyWrong() {
        startCountdown(600, every: 300)
        advance(320)   // the app was suspended past the mark
        XCTAssertTrue(spoken.isEmpty)
        advance(220)
        XCTAssertEqual(spoken, ["1 minute left"])
    }

    func testCountdownEndsOnTimeEvenIfTheAppWasSuspended() {
        startCountdown(120, every: 60)
        advance(500)
        XCTAssertTrue(timer.timeIsUp)
        XCTAssertEqual(timer.elapsed, 120)
        XCTAssertEqual(chimes, 1)
    }

    func testCountdownKeepsItsTimeLeftAcrossAPause() {
        startCountdown(120, every: 60)
        advance(30)
        timer.pauseTimer()
        clock += 500
        XCTAssertEqual(timer.remaining, 90)
        timer.startTimer()
        advance(30)
        XCTAssertEqual(timer.remaining, 60)
        XCTAssertEqual(spoken, ["1 minute left"])
    }

    /// A countdown ends at its own time: the auto-stop time doesn't cut it short.
    func testCountdownIsNotCutShortByAutoStop() {
        timer.autoStopSeconds = { 60 }
        startCountdown(180, every: 300)
        advance(100)
        XCTAssertTrue(timer.isTimerRunning)
        XCTAssertFalse(spoken.contains(AutoStop.warningPhrase))
    }

    func testCountdownLengthIsSavedAndKeptWithinTheWheel() {
        timer.countdownSeconds = 25 * 60
        XCTAssertEqual(TimerManager().countdownSeconds, 25 * 60)
        timer.countdownSeconds = 5
        XCTAssertEqual(timer.countdownSeconds, 60)
        timer.countdownSeconds = 99 * 3600
        XCTAssertEqual(timer.countdownSeconds, 3 * 3600)
        XCTAssertEqual(TimerManager.countdownSteps.first, 60)
        XCTAssertEqual(TimerManager.countdownSteps.last, 3 * 3600)
        XCTAssertEqual(TimerManager.countdownSteps, TimerManager.countdownSteps.sorted())
        XCTAssertTrue(TimerManager.countdownSteps.contains(TimerManager.defaultCountdown))
    }

    func testANewLengthClearsTimeIsUp() {
        startCountdown(60, every: 30)
        advance(60)
        XCTAssertTrue(timer.timeIsUp)
        timer.countdownSeconds = 120
        XCTAssertFalse(timer.timeIsUp)
        XCTAssertEqual(timer.remaining, 120)
    }

    func testStartAfterTimeIsUpBeginsAgainFromTheTop() {
        startCountdown(60, every: 30)
        advance(60)
        timer.startTimer()
        XCTAssertTrue(timer.isTimerRunning)
        XCTAssertEqual(timer.remaining, 60)
        XCTAssertFalse(timer.timeIsUp)
    }

    func testRemainingPhrases() {
        XCTAssertEqual(TimerManager.remainingPhrase(for: 300), "5 minutes left")
        XCTAssertEqual(TimerManager.remainingPhrase(for: 90), "1 minute and 30 seconds left")
        XCTAssertNil(TimerManager.remainingPhrase(for: 0))
    }

    // MARK: - Clock

    private func startClock(every: Int) {
        timer.setMode(.clock)
        timer.announceEvery = every
        timer.startTimer()
    }

    func testClockSaysTheTimeAtStartAndOnTheRoundMarks() {
        startClock(every: 900)
        XCTAssertEqual(spoken, ["It's 13:46"])
        advance(799)   // 13:59:59
        XCTAssertEqual(spoken.count, 1)
        advance(1)
        XCTAssertEqual(spoken, ["It's 13:46", "It's 14:00"])
        advance(900)
        XCTAssertEqual(spoken.last, "It's 14:15")
    }

    func testClockMarksFollowTheLocalHour() {
        timer.timeZone = TimeZone(secondsFromGMT: 5 * 3600 + 1800)!   // 19:16:40 there
        startClock(every: 3600)
        XCTAssertEqual(spoken, ["It's 19:16"])
        advance(2600)   // 20:00:00 there, 14:30 UTC
        XCTAssertEqual(spoken.last, "It's 20:00")
    }

    func testClockSkipsATimeThatIsAlreadyPast() {
        startClock(every: 900)
        advance(820)   // suspended until 20 s after 14:00
        XCTAssertEqual(spoken, ["It's 13:46"])
        advance(880)
        XCTAssertEqual(spoken.last, "It's 14:15")
    }

    func testClockCannotBePausedAndStopsOnAutoStop() {
        timer.autoStopSeconds = { AutoStop.thirtyMinutes.limit }
        startClock(every: 3600)
        timer.pauseTimer()
        XCTAssertTrue(timer.isTimerRunning)
        XCTAssertFalse(timer.isPaused)

        advance(1740)
        XCTAssertEqual(spoken.last, AutoStop.warningPhrase)
        advance(60)
        XCTAssertFalse(timer.isActive)
        XCTAssertTrue(timer.stoppedAutomatically)
    }

    func testChangingTheClockIntervalDoesNotSpeakAtOnce() {
        startClock(every: 3600)
        advance(100)
        timer.announceEvery = 300
        advance(1)
        XCTAssertEqual(spoken.count, 1)
        advance(99)   // 13:50:00
        XCTAssertEqual(spoken.last, "It's 13:50")
    }

    func testClockTexts() {
        let date = Date(timeIntervalSince1970: 1_000_000)
        func plain(_ text: String) -> String {   // iOS puts a narrow space before PM
            text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{A0}", with: " ")
        }
        XCTAssertEqual(TimerManager.clockDisplay(for: date, timeZone: utc, uses24Hour: true), "13:46")
        XCTAssertEqual(TimerManager.clockDisplay(for: date, timeZone: utc, uses24Hour: false), "1:46")
        XCTAssertEqual(TimerManager.clockPeriod(for: date, language: "en", timeZone: utc, uses24Hour: false), "PM")
        XCTAssertEqual(TimerManager.clockPeriod(for: date, language: "en", timeZone: utc, uses24Hour: true), "")
        XCTAssertEqual(plain(TimerManager.clockPhrase(for: date, language: "en", timeZone: utc, uses24Hour: false)),
                       "It's 1:46 PM")
        XCTAssertEqual(plain(TimerManager.clockLabel(for: date, language: "en", timeZone: utc, uses24Hour: false)), "1:46 PM")
        XCTAssertEqual(TimerManager.clockLabel(for: date, language: "de", timeZone: utc, uses24Hour: true), "13:46")
        XCTAssertEqual(TimerManager.clockLabel(for: date, language: "ja", timeZone: utc, uses24Hour: false), "午後1:46")
        XCTAssertEqual(TimerManager.clockProgress(at: date, every: 900, timeZone: utc), 100.0 / 900, accuracy: 0.0001)
    }

    // MARK: - Say it now, and Siri

    func testSayNowTellsTheTimeOfTheMode() {
        timer.sayNow()
        XCTAssertTrue(spoken.isEmpty, "a stopwatch at zero has nothing to say")
        timer.announceEvery = 60
        timer.startTimer()
        advance(42)
        timer.sayNow()
        XCTAssertEqual(spoken, ["42 seconds"])
        timer.resetTimer()

        timer.setMode(.countdown)
        timer.countdownSeconds = 120
        timer.sayNow()
        XCTAssertEqual(spoken.last, "2 minutes left")

        timer.setMode(.clock)
        timer.sayNow()
        XCTAssertEqual(spoken.last, "It's 13:47")   // 42 seconds went by above
        XCTAssertFalse(timer.isActive, "hearing the time doesn't start a session")
    }

    func testStartFreshSwitchesModeAndLengthEvenMidSession() {
        timer.startTimer()
        advance(10)
        timer.startFresh(mode: .countdown, countdownSeconds: 20 * 60)
        XCTAssertEqual(timer.mode, .countdown)
        XCTAssertTrue(timer.isTimerRunning)
        XCTAssertEqual(timer.remaining, 20 * 60)
        XCTAssertEqual(timer.elapsed, 0)

        timer.startFresh()
        XCTAssertEqual(timer.mode, .countdown, "no mode given: the one TimeTell is on")
        XCTAssertEqual(timer.remaining, 20 * 60)
    }

    func testShortcutModesMatchTheAppsModes() {
        XCTAssertEqual(TimeTellModeOption.stopwatch.mode, .stopwatch)
        XCTAssertEqual(TimeTellModeOption.countdown.mode, .countdown)
        XCTAssertEqual(TimeTellModeOption.clock.mode, .clock)
        // Saved shortcuts remember these words: they must never change.
        XCTAssertEqual(TimeTellModeOption.allCases.map(\.rawValue), ["stopwatch", "countdown", "clock"])
        XCTAssertEqual(Set(TimeTellModeOption.caseDisplayRepresentations.keys), Set(TimeTellModeOption.allCases))
    }
}
