import AppKit
import CoreGraphics
import Foundation

enum MappingCommand: String {
    case hotkey
    case status
    case select
    case mapTest = "map-test"
    case mapFull = "map-full"
    case restartDriver = "restart-driver"
}

struct CommandLineOptions {
    let command: MappingCommand
    let tabletIndex: Int?

    static func parse(_ arguments: [String]) throws -> CommandLineOptions {
        guard let commandArgument = arguments.first,
              let command = MappingCommand(rawValue: commandArgument)
        else {
            throw MappingError.invalidArguments(usage)
        }

        var tabletIndex: Int?
        var index = 1
        while index < arguments.count {
            switch arguments[index] {
            case "--tablet":
                index += 1
                guard index < arguments.count,
                      let value = Int(arguments[index]),
                      value > 0
                else {
                    throw MappingError.invalidArguments("--tablet requires a positive, 1-based tablet index.\n\n\(usage)")
                }
                tabletIndex = value
            case "--help", "-h":
                throw MappingError.invalidArguments(usage)
            default:
                throw MappingError.invalidArguments("Unknown argument: \(arguments[index])\n\n\(usage)")
            }
            index += 1
        }

        return CommandLineOptions(command: command, tabletIndex: tabletIndex)
    }

    static let usage = """
    Usage: wacom-map <command> [--tablet INDEX]

      status      Show connected tablets, transducers, and current mappings.
      select      Select and apply a mapping rectangle on the display under the pointer.
      hotkey      Run as a resident app listening for Control-Option-Command-P.
      map-test    Map the tablet to the center 50% of the primary display.
      map-full    Map the tablet to the full primary display.
      restart-driver
                  Restart the current user's Wacom driver service.

    The mapping commands modify the Wacom driver's global transducer mapping.
    """
}

@MainActor
struct CommandLineTool {
    let output: (String) -> Void

    func run(arguments: [String]) throws {
        if arguments.contains("--help") || arguments.contains("-h") {
            output(CommandLineOptions.usage)
            return
        }

        let options = try CommandLineOptions.parse(arguments)
        if options.command == .restartDriver {
            try WacomDriverRestarter().restart()
            output("Wacom driver service restarted.")
            return
        }
        let applicationToRestore = options.command == .hotkey
            ? NSWorkspace.shared.frontmostApplication
            : nil
        if options.command == .select || options.command == .hotkey {
            let application = NSApplication.shared
            application.setActivationPolicy(.accessory)
            application.activate(ignoringOtherApps: true)
            NSRunningApplication.current.activate(options: [.activateAllWindows])
        }
        let driver = try WacomDriverClient(
            requestAutomationPermission: options.command == .select || options.command == .hotkey
        )
        let tablets = if let tabletIndex = options.tabletIndex {
            [try driver.tablet(at: tabletIndex)]
        } else {
            try driver.tablets()
        }

        switch options.command {
        case .restartDriver:
            preconditionFailure("The restart command is handled before connecting to the driver.")
        case .hotkey:
            let tablet = try selectTablet(from: tablets, requestedIndex: options.tabletIndex, driver: driver)
            let application = HotKeyApplicationController(
                driver: driver,
                tablet: tablet,
                applicationToRestoreAfterLaunch: applicationToRestore,
                output: output
            )
            try application.run()
        case .status:
            try printStatus(tablets: tablets, driver: driver)
        case .select:
            let tablet = try selectTablet(from: tablets, requestedIndex: options.tabletIndex, driver: driver)
            let session = SelectionOverlaySession(driver: driver, tablet: tablet, output: output)
            try session.run()
        case .mapTest, .mapFull:
            let tablet = try selectTablet(from: tablets, requestedIndex: options.tabletIndex, driver: driver)
            let fullDisplay = try primaryDisplayRectangle()
            let target = options.command == .mapTest
                ? try fullDisplay.centered(fraction: 0.5)
                : fullDisplay

            output("Tablet: \(tablet.name) (index \(tablet.index), model \(tablet.model), ID \(tablet.uniqueID))")
            output("Primary display: \(fullDisplay)")
            output("Applying: \(target)")
            let after = try driver.mapAbsoluteTransducers(of: tablet, to: target)
            for transducer in after where transducer.isAbsolute {
                output("Verified transducer \(transducer.index) (\(transducer.name)): \(transducer.screenArea)")
            }
        }
    }

    private func printStatus(tablets: [TabletInfo], driver: WacomDriverClient) throws {
        guard !tablets.isEmpty else {
            output("The Wacom driver reported zero tablets.")
            return
        }

        for tablet in tablets {
            output("Tablet \(tablet.index): \(tablet.name)")
            output("  connected: \(tablet.isConnected ? "yes" : "no")")
            output("  model: \(tablet.model)")
            output("  unique ID: \(tablet.uniqueID)")
            output("  transducers: \(tablet.transducerCount)")

            for transducer in try driver.transducers(for: tablet) {
                output("    \(transducer.index): \(transducer.name)")
                output("       mode: \(fourCharString(transducer.positioningMode))")
                output("       screen: \(transducer.screenArea)")
            }
        }
    }

    private func selectTablet(
        from tablets: [TabletInfo],
        requestedIndex: Int?,
        driver: WacomDriverClient
    ) throws -> TabletInfo {
        if let requestedIndex {
            guard let tablet = tablets.first(where: { $0.index == requestedIndex && $0.isConnected }) else {
                throw MappingError.invalidArguments(
                    "Tablet index \(requestedIndex) does not exist or is not connected. Run `wacom-map status` to list tablets."
                )
            }
            guard try driver.transducers(for: tablet).contains(where: \.isAbsolute) else {
                throw MappingError.noConnectedTablet
            }
            return tablet
        }

        let candidates = try tablets.filter { tablet in
            guard tablet.isConnected else { return false }
            return try driver.transducers(for: tablet).contains(where: \.isAbsolute)
        }
        guard !candidates.isEmpty else { throw MappingError.noConnectedTablet }
        guard candidates.count == 1 else { throw MappingError.tooManyConnectedTablets(candidates) }
        return candidates[0]
    }

    private func primaryDisplayRectangle() throws -> ScreenRectangle {
        let displayID = CGMainDisplayID()
        guard displayID != kCGNullDirectDisplay,
              CGDisplayIsOnline(displayID) != 0
        else {
            throw MappingError.invalidRectangle("No online primary display was found.")
        }
        return try ScreenRectangle(displayBounds: CGDisplayBounds(displayID))
    }
}
