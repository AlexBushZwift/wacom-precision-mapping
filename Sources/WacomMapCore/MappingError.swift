import Foundation

enum MappingError: Error, CustomStringConvertible {
    case appleEvent(String)
    case coordinateOutOfRange(String)
    case driverReply(String)
    case driverRestart(String)
    case hotKey(String)
    case invalidArguments(String)
    case invalidRectangle(String)
    case noConnectedTablet
    case tooManyConnectedTablets([TabletInfo])
    case unsupportedTransducer(Int, String)

    var description: String {
        switch self {
        case .appleEvent(let message),
             .coordinateOutOfRange(let message),
             .driverReply(let message),
             .driverRestart(let message),
             .hotKey(let message),
             .invalidArguments(let message),
             .invalidRectangle(let message):
            return message
        case .noConnectedTablet:
            return "No connected Wacom tablet with an absolute-positioning transducer was found."
        case .tooManyConnectedTablets(let tablets):
            let choices = tablets.map { "  --tablet \($0.index)  \($0.name)" }.joined(separator: "\n")
            return "Multiple connected Wacom tablets were found. Choose one explicitly:\n\(choices)"
        case .unsupportedTransducer(let index, let mode):
            return "Transducer \(index) uses unsupported positioning mode '\(mode)'."
        }
    }
}
