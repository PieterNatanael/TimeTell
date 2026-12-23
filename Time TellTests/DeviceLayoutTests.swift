//
//  DeviceLayoutTests.swift
//  Time TellTests
//

import XCTest
@testable import Time_Tell

/// How the device is laid out and sized for the window it is in.
final class DeviceLayoutTests: XCTestCase {

    func testIPhonesAreNeverScaled() {
        // Upright and on their side: SE, a regular iPhone, a Pro Max.
        for size in [CGSize(width: 375, height: 647), CGSize(width: 393, height: 759), CGSize(width: 440, height: 860)] {
            XCTAssertEqual(DeviceLayout.scale(for: size, sideways: false), 1)
        }
        for size in [CGSize(width: 667, height: 375), CGSize(width: 734, height: 372), CGSize(width: 832, height: 419)] {
            XCTAssertTrue(DeviceLayout.sideways(size, compactHeight: true))
            XCTAssertEqual(DeviceLayout.scale(for: size, sideways: true), 1)
        }
    }

    func testIPadIsDrawnLarger() {
        let upright = CGSize(width: 820, height: 1136)
        XCTAssertFalse(DeviceLayout.sideways(upright, compactHeight: false))
        XCTAssertGreaterThan(DeviceLayout.scale(for: upright, sideways: false), 1.2)

        let wide = CGSize(width: 1180, height: 776)
        XCTAssertTrue(DeviceLayout.sideways(wide, compactHeight: false))
        XCTAssertGreaterThan(DeviceLayout.scale(for: wide, sideways: true), 1.4)
    }

    func testScaleNeverOverflowsTheWindow() {
        // Scaled, the layout still needs its smallest design size to fit.
        for size in [CGSize(width: 820, height: 1136), CGSize(width: 1024, height: 1322), CGSize(width: 1366, height: 980),
                     CGSize(width: 2000, height: 2000)] {
            let side = DeviceLayout.sideways(size, compactHeight: false)
            let scale = DeviceLayout.scale(for: size, sideways: side)
            XCTAssertLessThanOrEqual(scale, 1.8)
            XCTAssertGreaterThanOrEqual(size.width / scale, (side ? 760 : 430) - 0.001)
            XCTAssertGreaterThanOrEqual(size.height / scale, (side ? 430 : 880) - 0.001)
        }
    }

    func testNarrowWindowsStayUpright() {
        // An iPad window in Split View, or a squarish window.
        XCTAssertFalse(DeviceLayout.sideways(CGSize(width: 500, height: 400), compactHeight: false))
        XCTAssertFalse(DeviceLayout.sideways(CGSize(width: 800, height: 780), compactHeight: false))
    }

    func testEmptyWindowIsNotScaled() {
        XCTAssertEqual(DeviceLayout.scale(for: .zero, sideways: false), 1)
    }
}
