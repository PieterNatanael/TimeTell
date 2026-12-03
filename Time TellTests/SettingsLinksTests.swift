//
//  SettingsLinksTests.swift
//  Time TellTests
//
//  The Help TimeTell and More from us links in Settings.
//

import XCTest
@testable import Time_Tell

final class SettingsLinksTests: XCTestCase {

    func testFeedbackEmailHasSubjectAndDeviceDetails() throws {
        let url = Feedback.mailURL()
        XCTAssertEqual(url.scheme, "mailto")
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, "pieternatanael@icloud.com")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["subject"], "TimeTell feedback")
        let body = try XCTUnwrap(items["body"])
        XCTAssertTrue(body.contains("TimeTell "), "app version")
        XCTAssertTrue(body.contains(UIDevice.current.systemVersion), "iOS version")
        XCTAssertFalse(Feedback.modelIdentifier().isEmpty)
    }

    func testReviewLinkPointsAtTimeTell() {
        XCTAssertEqual(TimeTellLinks.writeReview.absoluteString,
                       "https://apps.apple.com/app/id6479016269?action=write-review")
    }

    func testPrivacyAndTermsAreOnTheWebsite() {
        XCTAssertEqual(TimeTellLinks.privacy.absoluteString, "https://gogoodmood.com/apps/en/timetell/privacy/")
        XCTAssertEqual(TimeTellLinks.terms.absoluteString, "https://gogoodmood.com/apps/en/timetell/terms/")
    }

    func testMoreFromUsListsOnlySOSLightAndLBCWithIcons() {
        XCTAssertEqual(MoreApp.all.map(\.id), [6504213303, 6496689003])
        for app in MoreApp.all {
            XCTAssertNotNil(UIImage(named: app.imageName, in: Bundle(for: SubscriptionManager.self), with: nil),
                            "\(app.name) icon is in the asset catalog")
        }
    }
}
