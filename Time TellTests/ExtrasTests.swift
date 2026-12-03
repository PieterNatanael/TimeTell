//
//  ExtrasTests.swift
//  Time TellTests
//
//  Clock faces and app icons: which are Supporter extras, and that the
//  icons actually ship in the app.
//

import XCTest
import UIKit
@testable import Time_Tell

final class ExtrasTests: XCTestCase {

    func testOnlyClassicClockFaceIsFree() {
        XCTAssertEqual(ClockFace.allCases.filter { !$0.requiresSupporter }, [.classic])
        XCTAssertEqual(ClockFace.allCases.count, 5)
    }

    func testOnlyDefaultIconIsFree() {
        XCTAssertEqual(AppIconOption.allCases.filter { !$0.requiresSupporter }, [.standard])
        XCTAssertNil(AppIconOption.standard.iconName, "default = the primary icon")
        XCTAssertEqual(AppIconOption.sunset.iconName, "AppIcon-Sunset")
    }

    /// The build must register every extra icon as an alternate icon, or
    /// setAlternateIconName fails on the user's phone.
    func testAlternateIconsShipInTheApp() throws {
        let icons = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let alternates = try XCTUnwrap(icons["CFBundleAlternateIcons"] as? [String: Any],
                                       "no alternate icons in Info.plist")
        for option in AppIconOption.allCases {
            if let name = option.iconName {
                XCTAssertNotNil(alternates[name], "\(name) is missing from the app")
            }
            XCTAssertNotNil(UIImage(named: option.previewName), "\(option.previewName) preview is missing")
        }
    }
}
