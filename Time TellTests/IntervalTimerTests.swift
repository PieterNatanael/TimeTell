//
//  IntervalTimerTests.swift
//  Time TellTests
//
//  The Chime tab's timer: chimes on each interval from the clock, keeps its
//  time across a pause, skips chimes that would ring late, and resets on Stop.
//

import XCTest
import AVFoundation
@testable import Time_Tell

final class IntervalTimerTests: XCTestCase {

    private var clock = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private var chimes = 0
    private var manager: IntervalTimerManager!

    override func setUp() {
        super.setUp()
        chimes = 0
        manager = IntervalTimerManager(now: { [unowned self] in self.clock })
        manager.playChime = { [unowned self] in self.chimes += 1 }
        manager.speak = { _ in }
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

    func testBellIsAudibleAndNeverClips() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try XCTUnwrap(ChimeSound.bell.buffer(format: format))
        let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        let peak = samples.map(abs).max() ?? 0
        XCTAssertEqual(peak, ChimeSound.peak, accuracy: 0.001)
        XCTAssertLessThan(abs(samples.first!), 0.01, "starts without a click")
        XCTAssertLessThan(samples.suffix(100).map(abs).max()!, 0.05, "fades out by the end")
    }
}
