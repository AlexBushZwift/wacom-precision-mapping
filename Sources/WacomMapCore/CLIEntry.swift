import Foundation

@MainActor
public func runWacomMapCLI(arguments: [String]) -> Int32 {
    do {
        let effectiveArguments = if arguments.isEmpty,
                                    Bundle.main.bundleURL.pathExtension == "app" {
            [MappingCommand.hotkey.rawValue]
        } else {
            arguments
        }
        try CommandLineTool(output: writeOutputLine).run(arguments: effectiveArguments)
        return EXIT_SUCCESS
    } catch let error as MappingError {
        FileHandle.standardError.write(Data("error: \(error.description)\n".utf8))
        return EXIT_FAILURE
    } catch {
        FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
        return EXIT_FAILURE
    }
}

private func writeOutputLine(_ message: String) {
    FileHandle.standardOutput.write(Data("\(message)\n".utf8))
}
