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

    func testResidentModeDoesNotActivateApplicationAtLaunch() {
        XCTAssertFalse(MappingCommand.hotkey.activatesApplicationAtLaunch)
        XCTAssertTrue(MappingCommand.select.activatesApplicationAtLaunch)
    }

    func testRestartDriverModeParses() throws {
        let options = try CommandLineOptions.parse(["restart-driver"])

        XCTAssertEqual(options.command, .restartDriver)
        XCTAssertNil(options.tabletIndex)
    }

    func testWacomDriverServiceTargetUsesCurrentUserDomain() {
        XCTAssertEqual(
            WacomDriverRestarter.serviceTarget(userID: 502),
            "gui/502/com.wacom.wacomtablet"
        )
    }
}
