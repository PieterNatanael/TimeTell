//
//  GoodMomentsTests.swift
//  Time TellTests
//
//  What shows after a session: the tip line at most weekly and never to
//  Supporters; Apple's rating prompt only after a few good sessions, rarely,
//  and never on the same day as the tip line.
//

import XCTest
@testable import Time_Tell

final class GoodMomentsTests: XCTestCase {

    private var defaults: UserDefaults!
    private var day = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private let suite = "GoodMomentsTests"
    private let long = 30 * 60

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func session(_ seconds: Int, afterDays days: Double = 0) -> GoodMoments.Moment {
        day.addTimeInterval(days * 86_400)
        return GoodMoments.afterSession(seconds: seconds, defaults: defaults, now: day)
    }

    func testShortSessionsShowNothingAndDontCount() {
        XCTAssertEqual(session(9 * 60), .nothing)
        XCTAssertEqual(defaults.integer(forKey: GoodMoments.goodSessionsKey), 0)
    }

    func testTipLineAtMostWeekly() {
        XCTAssertEqual(session(10 * 60), .tipLine)
        XCTAssertEqual(session(long, afterDays: 3), .nothing, "too soon for a tip, too few sessions to rate")
        XCTAssertEqual(session(long, afterDays: 7), .tipLine)
    }

    func testRatingAfterThirdGoodSessionNotOnTipDay() {
        XCTAssertEqual(session(long), .tipLine)
        XCTAssertEqual(session(long, afterDays: 0.1), .nothing)
        XCTAssertEqual(session(long, afterDays: 0.1), .nothing, "3rd session, but the tip line was today")
        XCTAssertEqual(session(long, afterDays: 1), .askForRating)
        XCTAssertEqual(session(long, afterDays: 2), .nothing, "asked recently")
    }

    func testRatingAgainOnlyAfter120Days() {
        defaults.set(true, forKey: SubscriptionManager.supporterDefaultsKey)
        XCTAssertEqual(session(long), .nothing)
        XCTAssertEqual(session(long), .nothing)
        XCTAssertEqual(session(long), .askForRating)
        XCTAssertEqual(session(long, afterDays: 119), .nothing)
        XCTAssertEqual(session(long, afterDays: 1), .askForRating)
    }

    func testSupportersNeverSeeTheTipLine() {
        defaults.set(true, forKey: SubscriptionManager.supporterDefaultsKey)
        for _ in 0..<5 {
            XCTAssertNotEqual(session(long, afterDays: 8), .tipLine)
        }
    }
}
