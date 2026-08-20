import Darwin
import Foundation

struct WacomDriverRestarter: Sendable {
    static let serviceLabel = "com.wacom.wacomtablet"

    func restart() throws {
        let process = Process()
        let outputPipe = Pipe()
        let target = Self.serviceTarget(userID: getuid())

        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", target]
        process.standardOutput = outputPipe
        process.standardError = outputPipe

        do {
            try process.run()
        } catch {
            throw MappingError.driverRestart(
                "Could not run launchctl: \(error.localizedDescription)"
            )
        }

        process.waitUntilExit()
        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let details = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            let explanation = if let details, !details.isEmpty {
                details
            } else {
                "launchctl exited with status \(process.terminationStatus)."
            }
            throw MappingError.driverRestart(
                "Could not restart the Wacom driver. \(explanation)"
            )
        }
    }

    static func serviceTarget(userID: uid_t) -> String {
        "gui/\(userID)/\(serviceLabel)"
    }
}
