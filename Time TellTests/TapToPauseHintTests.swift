//
//  TapToPauseHintTests.swift
//  Time TellTests
//
//  "Tap the clock to pause" shows for the first few sessions, and stops
//  for good once someone has paused by tapping.
//

import XCTest
@testable import Time_Tell

final class TapToPauseHintTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "TapToPauseHintTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testShownForTheFirstThreeSessions() {
        for _ in 1...TapToPauseHint.showForFirstStarts {
            TapToPauseHint.noteStart(defaults: defaults)
            XCTAssertTrue(TapToPauseHint.shouldShow(defaults: defaults))
        }
        TapToPauseHint.noteStart(defaults: defaults)
        XCTAssertFalse(TapToPauseHint.shouldShow(defaults: defaults))
    }

    func testGoneOnceSomeonePausesByTapping() {
        TapToPauseHint.noteStart(defaults: defaults)
        TapToPauseHint.notePausedByTap(defaults: defaults)
        XCTAssertFalse(TapToPauseHint.shouldShow(defaults: defaults))
    }
}
