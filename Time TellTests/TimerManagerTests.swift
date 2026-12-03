//
//  TimerManagerTests.swift
//  Time TellTests
//
//  The TimeTell tab's talking stopwatch, driven by a fake clock and a
//  fake speaker so the tests run instantly and nothing plays out loud.
//

import XCTest
@testable import Time_Tell

final class TimerManagerTests: XCTestCase {

    private var clock = Date(timeIntervalSince1970: 1_000_000)
    private var spoken: [String] = []
    private var timer: TimerManager!

    override func setUp() {
        super.setUp()
        spoken = []
        timer = TimerManager(now: { [unowned self] in self.clock })
        timer.speak = { [unowned self] in self.spoken.append($0) }
        timer.autoStopSeconds = { AutoStop.hardLimit }
        timer.announceEvery = TimerManager.defaultInterval
    }

    override func tearDown() {
        timer.resetTimer()
        timer.announceEvery = TimerManager.defaultInterval
        timer = nil
        super.tearDown()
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

    /// 5 min was removed; anyone who had it saved gets the default.
    func testSavedFiveMinutesFallsBackToDefault() {
        UserDefaults.standard.set(300, forKey: TimerManager.intervalKey)
        XCTAssertEqual(TimerManager().announceEvery, TimerManager.defaultInterval)
    }

    func testIntervalIsSavedAndInvalidValuesFallBack() {
        timer.announceEvery = 60
        XCTAssertEqual(TimerManager().announceEvery, 60)

        timer.announceEvery = 7
        XCTAssertEqual(timer.announceEvery, TimerManager.defaultInterval)
    }

    func testIntervalLabels() {
        XCTAssertEqual(TimerManager.intervalChoices.map(TimerManager.intervalLabel), ["15s", "30s", "1 min"])
    }
}
