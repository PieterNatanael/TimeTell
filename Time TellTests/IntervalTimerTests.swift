//
//  IntervalTimerTests.swift
//  Time TellTests
//
//  The Chime tab's timer: chimes on each interval from the clock, keeps its
//  time across a pause, skips chimes that would ring late, resets on Stop,
//  ends by itself after a set number of rounds, and sums up each session.
//

import XCTest
import AVFoundation
@testable import Time_Tell

final class IntervalTimerTests: XCTestCase {

    private var clock = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private var chimes = 0
    private var ticks = 0
    private var countIn = false
    private var voice = true
    private var spoken: [String] = []
    private var manager: IntervalTimerManager!

    override func setUp() {
        super.setUp()
        chimes = 0
        ticks = 0
        countIn = false
        voice = true
        spoken = []
        manager = IntervalTimerManager(now: { [unowned self] in self.clock })
        manager.playChime = { [unowned self] in self.chimes += 1 }
        manager.playTick = { [unowned self] in self.ticks += 1 }
        manager.countsIn = { [unowned self] in self.countIn }
        manager.voiceOn = { [unowned self] in self.voice }
        manager.speak = { [unowned self] in self.spoken.append($0) }
        manager.autoStopSeconds = { AutoStop.hardLimit }
        manager.intervalSeconds = 30
    }

    override func tearDown() {
        manager.stop()
        manager = nil
        super.tearDown()
    }

    private func advance(_ seconds: TimeInterval) {
        clock.addTimeInterval(seconds)
        manager.tick()
    }

    func testChimesOncePerIntervalFromTheClock() {
        manager.start()
        advance(10)
        XCTAssertEqual(manager.secondsRemaining, 20)
        XCTAssertEqual(chimes, 0)

        advance(20)
        XCTAssertEqual(manager.intervalCount, 1)
        XCTAssertEqual(chimes, 1)
        XCTAssertEqual(manager.secondsRemaining, 30, "the next interval starts full")

        advance(0.5)   // further ticks in the same second don't chime again
        XCTAssertEqual(chimes, 1)

        advance(29.5)
        XCTAssertEqual(manager.intervalCount, 2)
        XCTAssertEqual(chimes, 2)
    }

    func testPauseKeepsTimeAndResumeCarriesOn() {
        manager.start()
        advance(20)
        manager.pause()
        XCTAssertTrue(manager.isPaused)

        clock.addTimeInterval(600)   // ten minutes paused don't count
        manager.resume()
        advance(5)
        XCTAssertEqual(manager.elapsed, 25)
        XCTAssertEqual(manager.secondsRemaining, 5)
        XCTAssertEqual(chimes, 0)
    }

    func testLateChimesAreSkippedButTheCountIsRight() {
        manager.start()
        advance(200)   // suspended for a while: the 180 s chime would be 20 s late
        XCTAssertEqual(manager.intervalCount, 6)
        XCTAssertEqual(chimes, 0)

        advance(10)    // 210 s, on time again
        XCTAssertEqual(manager.intervalCount, 7)
        XCTAssertEqual(chimes, 1)
    }

    func testStopResets() {
        manager.start()
        advance(45)
        manager.stop()
        XCTAssertFalse(manager.isRunning)
        XCTAssertFalse(manager.isPaused)
        XCTAssertEqual(manager.elapsed, 0)
        XCTAssertEqual(manager.intervalCount, 0)
        XCTAssertEqual(manager.secondsRemaining, 30)
    }

    func testTooShortIntervalDoesNotStart() {
        manager.intervalSeconds = 4
        manager.start()
        XCTAssertFalse(manager.isRunning)
    }

    func testEveryChimeSoundIsAudibleAndNeverClips() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        for sound in ChimeSound.allCases {
            let buffer = try XCTUnwrap(sound.buffer(format: format), sound.name)
            let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
            let peak = samples.map(abs).max() ?? 0
            XCTAssertLessThanOrEqual(peak, ChimeSound.peak + 0.001, "\(sound.name) stays below full scale")
            XCTAssertGreaterThan(peak, 0.3, "\(sound.name) is audible")
            XCTAssertLessThan(abs(samples.first!), 0.01, "\(sound.name) starts without a click")
            XCTAssertLessThan(samples.suffix(100).map(abs).max()!, 0.05, "\(sound.name) fades out by the end")
            XCTAssertLessThanOrEqual(sound.duration, 5, "\(sound.name) is done before the shortest interval")
        }
        XCTAssertEqual(ChimeSound.allCases.filter { !$0.requiresSupporter }, [.bell], "only the bell is free")
    }

    func testChimeSoundIsTheBellUnlessASupporterChoseAnother() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "IntervalTimerTests.sound"))
        defaults.removePersistentDomain(forName: "IntervalTimerTests.sound")
        XCTAssertEqual(ChimeSound.current(defaults: defaults), .bell)

        defaults.set(ChimeSound.gong.rawValue, forKey: ChimeSound.storageKey)
        XCTAssertEqual(ChimeSound.current(defaults: defaults), .bell, "support ended: back to the bell")

        defaults.set(true, forKey: SubscriptionManager.supporterDefaultsKey)
        XCTAssertEqual(ChimeSound.current(defaults: defaults), .gong)
        defaults.removePersistentDomain(forName: "IntervalTimerTests.sound")
    }

    // MARK: - Caption, rounds and summary

    func testCaptionShowsTheIntervalBeingTimed() {
        manager.start()
        XCTAssertEqual(manager.caption, "Interval 1", "never \"Interval 0\"")
        advance(30)
        XCTAssertEqual(manager.caption, "Interval 2")
    }

    func testRoundsEndTheSessionByItself() throws {
        manager.totalRounds = 3
        manager.start()
        XCTAssertEqual(manager.caption, "Round 1 of 3")
        advance(30)
        XCTAssertEqual(manager.caption, "Round 2 of 3")
        advance(30)
        XCTAssertEqual(manager.caption, "Round 3 of 3")
        XCTAssertNil(manager.finishedSession)

        advance(30)
        XCTAssertFalse(manager.isRunning)
        XCTAssertFalse(manager.isPaused)
        XCTAssertEqual(chimes, 3, "the last round ends with a chime too")
        let finished = try XCTUnwrap(manager.finishedSession)
        XCTAssertTrue(finished.completed)
        XCTAssertEqual(finished.seconds, 90)
        XCTAssertEqual(finished.text, "All 3 rounds done · 1:30")
    }

    func testRoundsFinishEvenIfTheAppWasSuspendedPastTheEnd() {
        manager.totalRounds = 2
        manager.start()
        advance(500)
        XCTAssertFalse(manager.isRunning)
        XCTAssertEqual(manager.finishedSession?.seconds, 60)
    }

    func testWhatIsSaidWithEachChime() {
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 3, rounds: 0), "Interval 3")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 1, rounds: 8), "Round 2")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 7, rounds: 8), "Last round")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 8, rounds: 8), "All 8 rounds done")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 1, rounds: 1), "Done")
    }

    func testStopSaysHowTheSessionWent() throws {
        manager.start()
        advance(20)
        XCTAssertNil(manager.end(), "nothing to sum up before the first chime")

        manager.start()
        advance(65)
        let summary = try XCTUnwrap(manager.end())
        XCTAssertEqual(summary.text, "2 chimes · 1:05")
        XCTAssertFalse(manager.isRunning)
        XCTAssertEqual(manager.intervalCount, 0)
    }

    func testSummaryTexts() {
        XCTAssertEqual(ChimeSessionSummary(chimes: 1, seconds: 30, rounds: 0, completed: false).text, "1 chime · 0:30")
        XCTAssertEqual(ChimeSessionSummary(chimes: 3, seconds: 95, rounds: 8, completed: false).text, "3 of 8 rounds · 1:35")
        XCTAssertEqual(ChimeSessionSummary(chimes: 1, seconds: 60, rounds: 1, completed: true).text, "Done · 1:00")
        XCTAssertEqual(ChimeSessionSummary.duration(3723), "1:02:03")
    }

    // MARK: - Work & Rest

    func testWorkAndRestTakeTurns() {
        manager.intervalSeconds = 40
        manager.restSeconds = 20
        manager.start()
        XCTAssertEqual(manager.caption, "Work · Round 1")
        XCTAssertEqual(manager.currentPartLength, 40)

        advance(40)
        XCTAssertTrue(manager.isResting)
        XCTAssertEqual(manager.caption, "Rest · Round 1")
        XCTAssertEqual(manager.secondsRemaining, 20)
        XCTAssertEqual(manager.currentPartLength, 20)
        XCTAssertEqual(chimes, 1)

        advance(20)
        XCTAssertFalse(manager.isResting)
        XCTAssertEqual(manager.caption, "Work · Round 2")
        XCTAssertEqual(manager.secondsRemaining, 40)
        XCTAssertEqual(chimes, 2)
    }

    func testWorkAndRestRoundsSkipTheLastRest() throws {
        manager.intervalSeconds = 20
        manager.restSeconds = 10
        manager.totalRounds = 2
        manager.start()
        advance(20)
        XCTAssertEqual(manager.caption, "Rest · Round 1 of 2")
        advance(10)
        XCTAssertEqual(manager.caption, "Work · Round 2 of 2")
        advance(19)
        XCTAssertTrue(manager.isRunning)

        advance(1)   // 20 + 10 + 20: no rest after the last round
        XCTAssertFalse(manager.isRunning)
        let finished = try XCTUnwrap(manager.finishedSession)
        XCTAssertEqual(finished.seconds, 50)
        XCTAssertEqual(finished.text, "All 2 rounds done · 0:50")
        XCTAssertEqual(chimes, 3)
    }

    func testWorkAndRestPhrases() {
        // No limit: work, rest, work, …
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 1, rounds: 0, workRest: true), "Rest")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 2, rounds: 0, workRest: true), "Work")
        // 3 rounds: W R W R W
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 1, rounds: 3, workRest: true), "Rest")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 2, rounds: 3, workRest: true), "Round 2")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 4, rounds: 3, workRest: true), "Last round")
        XCTAssertEqual(IntervalTimerManager.phrase(afterChime: 5, rounds: 3, workRest: true), "All 3 rounds done")
    }

    func testWorkAndRestStopCountsRounds() throws {
        manager.intervalSeconds = 30
        manager.restSeconds = 30
        manager.start()
        advance(130)   // W R W R, then 10 s into work 3
        let summary = try XCTUnwrap(manager.end())
        XCTAssertEqual(summary.text, "2 rounds · 2:10")
    }

    func testWorkAndRestNeedBothPartsLongEnough() {
        manager.intervalSeconds = 30
        manager.restSeconds = 3
        manager.start()
        XCTAssertFalse(manager.isRunning)
    }

    func testPlanLengths() {
        let tabata = ChimePlan(work: 20, rest: 10)
        XCTAssertEqual(tabata.seconds(forRounds: 8), 230, "8 rounds, no rest after the last")
        XCTAssertEqual(ChimePlan(work: 30).seconds(forRounds: 8), 240)
        XCTAssertTrue(tabata.position(at: 0) == (0, 20, 20))
        XCTAssertTrue(tabata.position(at: 25) == (1, 10, 5))
        XCTAssertTrue(tabata.position(at: 30) == (2, 20, 20))
        XCTAssertEqual(tabata.roundsDone(afterParts: 3), 2)
    }

    // MARK: - Options: count-in ticks, voice off

    func testTicksCountInEachChime() {
        countIn = true
        manager.start()
        advance(26)
        XCTAssertEqual(ticks, 0)
        advance(1)   // 3 seconds left
        XCTAssertEqual(ticks, 1)
        advance(0.5)
        XCTAssertEqual(ticks, 1, "one tick a second")
        advance(0.5)
        advance(1)
        XCTAssertEqual(ticks, 3)
        advance(1)
        XCTAssertEqual(chimes, 1)
        XCTAssertEqual(ticks, 3, "the chime itself is not a tick")

        advance(27)
        XCTAssertEqual(ticks, 4, "the next interval is counted in too")
    }

    func testTicksResumeWhereAPauseLeftThem() {
        countIn = true
        manager.start()
        advance(28)   // a tick at 2 seconds left
        manager.pause()
        clock.addTimeInterval(100)
        manager.resume()
        advance(0.2)
        XCTAssertEqual(ticks, 1, "the same second doesn't tick twice")
        advance(0.8)
        XCTAssertEqual(ticks, 2)
    }

    func testNoTicksWhenOffOrForShortIntervals() {
        manager.start()
        for _ in 0..<30 { advance(1) }
        XCTAssertEqual(ticks, 0, "off unless chosen in Settings")
        manager.stop()

        chimes = 0
        countIn = true
        manager.intervalSeconds = 5
        manager.start()
        for _ in 0..<20 { advance(1) }
        XCTAssertEqual(ticks, 0, "5-second intervals would tick nearly all the time")
        XCTAssertEqual(chimes, 4)

        XCTAssertTrue(ChimeOptions.ticks(remaining: 3, partLength: 10))
        XCTAssertTrue(ChimeOptions.ticks(remaining: 1, partLength: 10))
        XCTAssertFalse(ChimeOptions.ticks(remaining: 4, partLength: 10))
        XCTAssertFalse(ChimeOptions.ticks(remaining: 10, partLength: 10))
        XCTAssertFalse(ChimeOptions.ticks(remaining: 3, partLength: 9))
    }

    func testTicksCountInRestToo() {
        countIn = true
        manager.intervalSeconds = 40
        manager.restSeconds = 20
        manager.start()
        advance(40)
        XCTAssertEqual(ticks, 0, "one jump: no second in the count-in was seen")
        advance(17)
        advance(1)
        advance(1)
        XCTAssertEqual(ticks, 3)
    }

    func testTickIsShortAndSofterThanTheChime() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try XCTUnwrap(ChimeSound.tickBuffer(format: format))
        let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        let peak = samples.map(abs).max() ?? 0
        XCTAssertLessThan(Double(buffer.frameLength) / 44_100, 0.25)
        XCTAssertGreaterThan(peak, 0.1, "audible")
        XCTAssertLessThan(peak, ChimeSound.peak * 0.6, "well below the chime")
        XCTAssertLessThan(samples.suffix(50).map(abs).max()!, 0.02, "no click at the end")
    }

    func testVoiceOffLeavesOnlyTheChime() {
        voice = false
        manager.intervalSeconds = 7   // so the warning doesn't land on a chime
        manager.autoStopSeconds = { AutoStop.thirtyMinutes.limit }
        manager.start()
        advance(1740)
        XCTAssertTrue(spoken.isEmpty, "not even the auto-stop warning")
        let chimesBefore = chimes
        advance(60)
        XCTAssertFalse(manager.isRunning)
        XCTAssertEqual(chimes, chimesBefore + 1, "the session still ends with a chime")
        XCTAssertTrue(spoken.isEmpty)
    }

    func testOptionsDefaultToVoiceOnAndNoTicks() {
        let defaults = UserDefaults.standard
        let saved = (defaults.object(forKey: ChimeOptions.voiceKey), defaults.object(forKey: ChimeOptions.countInKey))
        defer {
            defaults.set(saved.0, forKey: ChimeOptions.voiceKey)
            defaults.set(saved.1, forKey: ChimeOptions.countInKey)
        }
        defaults.removeObject(forKey: ChimeOptions.voiceKey)
        defaults.removeObject(forKey: ChimeOptions.countInKey)
        XCTAssertTrue(ChimeOptions.voice)
        XCTAssertFalse(ChimeOptions.countIn)
        defaults.set(false, forKey: ChimeOptions.voiceKey)
        defaults.set(true, forKey: ChimeOptions.countInKey)
        XCTAssertFalse(ChimeOptions.voice)
        XCTAssertTrue(ChimeOptions.countIn)
    }

    // MARK: - Auto-stop

    func testAutoStopWarnsThenEndsWithASummary() throws {
        manager.intervalSeconds = 7   // so the warning doesn't land on a chime
        manager.autoStopSeconds = { AutoStop.thirtyMinutes.limit }
        manager.start()
        advance(1739)
        XCTAssertFalse(spoken.contains(AutoStop.warningPhrase))
        advance(1)
        XCTAssertEqual(spoken.last, AutoStop.warningPhrase)

        advance(60)
        XCTAssertFalse(manager.isRunning)
        let summary = try XCTUnwrap(manager.finishedSession)
        XCTAssertTrue(summary.autoStopped)
        XCTAssertEqual(summary.text, "Stopped after 30:00")
    }

    func testAutoStopAppliesToWorkAndRest() {
        manager.intervalSeconds = 40
        manager.restSeconds = 20
        manager.autoStopSeconds = { AutoStop.oneHour.limit }
        manager.start()
        advance(3599)
        XCTAssertTrue(manager.isRunning)
        advance(1)
        XCTAssertFalse(manager.isRunning)
        XCTAssertEqual(manager.finishedSession?.text, "Stopped after 1:00:00")
    }
}
