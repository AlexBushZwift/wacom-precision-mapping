import CoreGraphics
import XCTest
@testable import WacomMapCore

final class DisplayTargetResolverTests: XCTestCase {
    private let displays = [
        DisplayTargetSnapshot(id: 1, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        DisplayTargetSnapshot(id: 2, bounds: CGRect(x: 1512, y: -100, width: 1920, height: 1080))
    ]

    func testCurrentWacomMappingSelectsExternalDisplayAheadOfPointer() throws {
        let mapping = try ScreenRectangle(left: 1700, top: 100, right: 3000, bottom: 900)

        XCTAssertEqual(
            DisplayTargetResolver.displayID(
                from: displays,
                currentMapping: mapping,
                pointerDisplayID: 1
            ),
            2
        )
    }

    func testUserSelectionPrefersPointerWhenDisplayToggleMappingIsStale() throws {
        let staleMapping = try ScreenRectangle(left: 0, top: 0, right: 1512, bottom: 982)

        XCTAssertEqual(
            DisplayTargetResolver.displayID(
                from: displays,
                currentMapping: staleMapping,
                pointerDisplayID: 2,
                preferPointerDisplay: true
            ),
            2
        )
    }

    func testPreferredDisplayStillWinsForDisplayConfigurationRefresh() throws {
        let staleMapping = try ScreenRectangle(left: 0, top: 0, right: 1512, bottom: 982)

        XCTAssertEqual(
            DisplayTargetResolver.displayID(
                from: displays,
                currentMapping: staleMapping,
                pointerDisplayID: 2,
                preferredDisplayID: 1,
                preferPointerDisplay: true
            ),
            1
        )
    }

    func testDesktopSpanningMappingFallsBackToPointerDisplay() throws {
        let mapping = try ScreenRectangle(left: 0, top: -100, right: 3432, bottom: 982)

        XCTAssertEqual(
            DisplayTargetResolver.displayID(
                from: displays,
                currentMapping: mapping,
                pointerDisplayID: 2
            ),
            2
        )
    }

    func testPreferredDisplaySurvivesResolutionChange() throws {
        let resizedDisplays = [
            DisplayTargetSnapshot(id: 1, bounds: CGRect(x: 0, y: 0, width: 1728, height: 1117)),
            displays[1]
        ]
        let staleMapping = try ScreenRectangle(left: 0, top: 0, right: 1512, bottom: 982)

        XCTAssertEqual(
            DisplayTargetResolver.displayID(
                from: resizedDisplays,
                currentMapping: staleMapping,
                pointerDisplayID: 2,
                preferredDisplayID: 1
            ),
            1
        )
    }

    func testRemovedPreferredDisplayFallsBackSafely() {
        XCTAssertEqual(
            DisplayTargetResolver.displayID(
                from: [displays[0]],
                currentMapping: nil,
                pointerDisplayID: 1,
                preferredDisplayID: 2
            ),
            1
        )
    }
}
