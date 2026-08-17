import XCTest
@testable import WacomMapCore

final class ScreenRectangleTests: XCTestCase {
    func testCenterHalfPreservesCenterAndHalvesBothDimensions() throws {
        let full = try ScreenRectangle(left: 0, top: 0, right: 2560, bottom: 1600)
        let result = try full.centered(fraction: 0.5)
        let expected = try ScreenRectangle(left: 640, top: 400, right: 1920, bottom: 1200)

        XCTAssertEqual(result, expected)
    }

    func testCenterCalculationSupportsAnOffsetDisplay() throws {
        let full = try ScreenRectangle(left: -1920, top: 200, right: 0, bottom: 1280)
        let result = try full.centered(fraction: 0.5)
        let expected = try ScreenRectangle(left: -1440, top: 470, right: -480, bottom: 1010)

        XCTAssertEqual(result, expected)
    }

    func testQuickDrawPayloadUsesTopLeftBottomRightFieldOrder() throws {
        let rectangle = try ScreenRectangle(left: 10, top: 20, right: 110, bottom: 220)
        let payload = try QuickDrawRectangle(rectangle)

        XCTAssertEqual(payload.top, 20)
        XCTAssertEqual(payload.left, 10)
        XCTAssertEqual(payload.bottom, 220)
        XCTAssertEqual(payload.right, 110)
        XCTAssertEqual(try payload.screenRectangle(), rectangle)
        XCTAssertEqual(MemoryLayout<QuickDrawRectangle>.size, 8)
    }

    func testQuickDrawRangeViolationsAreRejected() throws {
        let rectangle = try ScreenRectangle(left: 0, top: 0, right: 40_000, bottom: 100)

        XCTAssertThrowsError(try QuickDrawRectangle(rectangle))
    }
}
