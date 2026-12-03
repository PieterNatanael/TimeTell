//
//  SubscriptionManagerTests.swift
//  Time TellTests
//
//  Runs against a local StoreKit test session (TimeTellSubscriptions.storekit):
//  no Apple ID, no network, and the prices there are placeholders, not the
//  real App Store Connect prices.
//

import XCTest
import StoreKit
import StoreKitTest
@testable import Time_Tell

@MainActor
final class SubscriptionManagerTests: XCTestCase {

    private var session: SKTestSession!

    override func setUp() async throws {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "TimeTellSubscriptions", withExtension: "storekit"),
            "TimeTellSubscriptions.storekit is missing from the test bundle"
        )
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        clearDefaults()
    }

    override func tearDown() async throws {
        session.clearTransactions()
        clearDefaults()
    }

    private func clearDefaults() {
        for key in ["isSubscribed", "Supporter.hasTipped", SubscriptionManager.supporterDefaultsKey,
                    "GoodMoments.lastTipMention"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    func testProductsLoad() async {
        let manager = SubscriptionManager()
        await manager.fetchProducts()
        XCTAssertEqual(manager.yearly?.id, SubscriptionManager.yearlyID)
        XCTAssertEqual(manager.tips.map(\.id), SubscriptionManager.tipIDs, "tips sorted smallest first")
    }

    func testTipMakesSupporter() async throws {
        let manager = SubscriptionManager()
        await manager.refreshEntitlements()
        XCTAssertFalse(manager.isSupporter)

        _ = try await session.buyProduct(identifier: "com.timetell.tip.medium")
        for _ in 0..<50 where !manager.isSupporter {
            await manager.refreshEntitlements()
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertTrue(manager.isSupporter)
        XCTAssertFalse(manager.isSubscribed, "a tip is not a subscription")
        XCTAssertTrue(UserDefaults.standard.bool(forKey: SubscriptionManager.supporterDefaultsKey))
    }

    /// People still on the old weekly plan keep their Supporter extras.
    func testOldWeeklySubscriberIsSupporter() async throws {
        let manager = SubscriptionManager()
        _ = try await session.buyProduct(identifier: SubscriptionManager.weeklyID)
        await expectSubscribed(true, manager)
        XCTAssertTrue(manager.isSupporter)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: SubscriptionManager.supporterDefaultsKey))
    }

    /// Lifetime is for people who downloaded it from the App Store while it
    /// was paid. Xcode and TestFlight installs (sandbox) report a made-up old
    /// date and must not count.
    func testLifetimeOnlyForRealAppStoreDownloadsBeforeTheCutoff() {
        let sandboxDate = Date(timeIntervalSince1970: 1_375_340_400)   // 1 Aug 2013
        let afterCutoff = SubscriptionManager.grandfatherCutoff.addingTimeInterval(86_400)
        XCTAssertTrue(SubscriptionManager.grantsLifetime(environment: .production, originalPurchaseDate: sandboxDate))
        XCTAssertFalse(SubscriptionManager.grantsLifetime(environment: .sandbox, originalPurchaseDate: sandboxDate))
        XCTAssertFalse(SubscriptionManager.grantsLifetime(environment: .xcode, originalPurchaseDate: sandboxDate))
        XCTAssertFalse(SubscriptionManager.grantsLifetime(environment: .production, originalPurchaseDate: afterCutoff))
    }

    func testOnlyThreeThemesAreSupporterExtras() {
        XCTAssertEqual(AppTheme.allCases.filter(\.requiresSupporter), [.sunset, .forest, .lavender])
    }

    func testYearlyPurchaseMakesSupporter() async throws {
        let manager = SubscriptionManager()
        await expectSubscribed(false, manager)

        _ = try await session.buyProduct(identifier: SubscriptionManager.yearlyID)
        await expectSubscribed(true, manager)
        XCTAssertTrue(manager.isSupporter)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: "isSubscribed"))
    }

    /// The bug this fixes: an expired subscription used to stay premium forever.
    func testExpiredSubscriptionLosesPremium() async throws {
        let manager = SubscriptionManager()
        _ = try await session.buyProduct(identifier: SubscriptionManager.monthlyID)
        await expectSubscribed(true, manager)

        try session.expireSubscription(productIdentifier: SubscriptionManager.monthlyID)
        await expectSubscribed(false, manager)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: "isSubscribed"))
        XCTAssertFalse(manager.isSupporter)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: SubscriptionManager.supporterDefaultsKey))
    }

    func testRefundedSubscriptionLosesPremium() async throws {
        let manager = SubscriptionManager()
        let transaction = try await session.buyProduct(identifier: SubscriptionManager.yearlyID)
        await expectSubscribed(true, manager)

        try session.refundTransaction(identifier: UInt(transaction.id))
        await expectSubscribed(false, manager)
    }

    /// A device that saved isSubscribed = true under the old code, with no
    /// active subscription behind it, must lose premium on the next launch.
    func testStaleSavedFlagIsCleared() async {
        UserDefaults.standard.set(true, forKey: "isSubscribed")
        let manager = SubscriptionManager()
        XCTAssertTrue(manager.isSubscribed, "cached value shows on the first frame")

        await expectSubscribed(false, manager)
    }

    // SKTestSession applies purchases, expiries, refunds and resets
    // asynchronously, so re-check for up to 5 seconds before failing.
    private func expectSubscribed(_ expected: Bool, _ manager: SubscriptionManager,
                                  file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<50 {
            await manager.refreshEntitlements()
            if manager.isSubscribed == expected { return }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("isSubscribed stayed \(manager.isSubscribed), expected \(expected)", file: file, line: line)
    }
}
