import CoreGraphics
import XCTest
@testable import WacomMapCore

final class SelectionGeometryTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)

    func testLockedSelectionUsesEightByFiveRatioInEveryDirection() {
        let origin = CGPoint(x: 500, y: 400)
        let points = [
            CGPoint(x: 820, y: 600),
            CGPoint(x: 180, y: 600),
            CGPoint(x: 820, y: 200),
            CGPoint(x: 180, y: 200)
        ]

        for point in points {
            let rectangle = SelectionGeometry.rectangle(
                from: origin,
                to: point,
                inside: bounds,
                lockAspectRatio: true
            )
            XCTAssertEqual(rectangle.width / rectangle.height, 1.6, accuracy: 0.0001)
            XCTAssertTrue(bounds.contains(rectangle))
        }
    }

    func testLockedSelectionScalesDownAtDisplayEdge() {
        let rectangle = SelectionGeometry.rectangle(
            from: CGPoint(x: 900, y: 700),
            to: CGPoint(x: 1000, y: 800),
            inside: bounds,
            lockAspectRatio: true
        )

        XCTAssertEqual(rectangle, CGRect(x: 900, y: 700, width: 100, height: 62.5))
        XCTAssertTrue(bounds.contains(rectangle))
    }

    func testOptionFreeformPreservesArbitraryRatio() {
        let rectangle = SelectionGeometry.rectangle(
            from: CGPoint(x: 100, y: 100),
            to: CGPoint(x: 400, y: 700),
            inside: bounds,
            lockAspectRatio: false
        )

        XCTAssertEqual(rectangle, CGRect(x: 100, y: 100, width: 300, height: 600))
    }

    func testCoordinateConversionFlipsYAxisAndAddsDisplayOrigin() throws {
        let rectangle = try DisplayCoordinateConverter.wacomRectangle(
            from: CGRect(x: 100, y: 200, width: 640, height: 400),
            overlayBounds: CGRect(x: 0, y: 0, width: 1512, height: 982),
            displayBounds: CGRect(x: 1512, y: -100, width: 1512, height: 982)
        )

        XCTAssertEqual(
            rectangle,
            try ScreenRectangle(left: 1612, top: 282, right: 2252, bottom: 682)
        )
    }

    func testFullOverlayConvertsToFullDisplayExactly() throws {
        let display = CGRect(x: -1920, y: 100, width: 1920, height: 1080)
        let rectangle = try DisplayCoordinateConverter.wacomRectangle(
            from: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            overlayBounds: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            displayBounds: display
        )

        XCTAssertEqual(
            rectangle,
            try ScreenRectangle(left: -1920, top: 100, right: 0, bottom: 1180)
        )
    }
}
