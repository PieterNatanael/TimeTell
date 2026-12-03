//
//  ScreenAwakeTests.swift
//  Time TellTests
//
//  "Keep screen on": the phone doesn't auto-lock while a session runs,
//  unless it's turned off in Settings, and stopping one timer doesn't let
//  the phone lock under the other.
//

import XCTest
import UIKit
@testable import Time_Tell

final class ScreenAwakeTests: XCTestCase {

    private let suite = "ScreenAwakeTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        ScreenAwake.defaults = defaults
    }

    override func tearDown() {
        ScreenAwake.defaults = .standard
        defaults.removePersistentDomain(forName: suite)
        ScreenAwake.update()
        super.tearDown()
    }

    private var screenStaysOn: Bool { UIApplication.shared.isIdleTimerDisabled }

    func testOnByDefaultWhileASessionRuns() {
        XCTAssertTrue(ScreenAwake.isEnabled)
        let timer = TimerManager()
        timer.speak = { _ in }
        timer.startTimer()
        XCTAssertTrue(screenStaysOn)
        timer.pauseTimer()
        XCTAssertFalse(screenStaysOn, "a paused session lets the phone lock")
        timer.resetTimer()
    }

    func testTurnedOffTheScreenLocksAsUsual() {
        defaults.set(false, forKey: ScreenAwake.storageKey)
        let timer = TimerManager()
        timer.speak = { _ in }
        timer.startTimer()
        XCTAssertFalse(screenStaysOn)
        XCTAssertTrue(timer.isTimerRunning, "the timer runs either way")

        defaults.set(true, forKey: ScreenAwake.storageKey)   // changed mid-session
        ScreenAwake.update()
        XCTAssertTrue(screenStaysOn)
        timer.resetTimer()
    }

    func testStoppingOneTimerKeepsTheScreenOnForTheOther() {
        let timer = TimerManager()
        timer.speak = { _ in }
        let chime = IntervalTimerManager()
        chime.playChime = {}
        chime.speak = { _ in }

        timer.startTimer()
        chime.start()
        timer.resetTimer()
        XCTAssertTrue(screenStaysOn, "Chime is still running")
        chime.stop()
        XCTAssertFalse(screenStaysOn)
    }
}
