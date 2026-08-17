import XCTest
@testable import WacomMapCore

final class CommandLineOptionsTests: XCTestCase {
    func testHotKeyModeParsesWithTabletSelection() throws {
        let options = try CommandLineOptions.parse(["hotkey", "--tablet", "2"])

        XCTAssertEqual(options.command, .hotkey)
        XCTAssertEqual(options.tabletIndex, 2)
    }

    func testHotKeyModeRejectsUnknownArguments() {
        XCTAssertThrowsError(try CommandLineOptions.parse(["hotkey", "--shortcut", "P"]))
    }
}
