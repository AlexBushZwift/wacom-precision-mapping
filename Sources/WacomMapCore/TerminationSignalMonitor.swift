import Darwin
import Dispatch

@MainActor
final class TerminationSignalMonitor {
    private var sources: [DispatchSourceSignal] = []

    init(action: @escaping @MainActor @Sendable () -> Void) {
        for signalNumber in [SIGINT, SIGTERM] {
            Darwin.signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler {
                Task { @MainActor in
                    action()
                }
            }
            source.resume()
            sources.append(source)
        }
    }

    func invalidate() {
        for source in sources {
            source.cancel()
        }
        sources.removeAll()
        Darwin.signal(SIGINT, SIG_DFL)
        Darwin.signal(SIGTERM, SIG_DFL)
    }
}
