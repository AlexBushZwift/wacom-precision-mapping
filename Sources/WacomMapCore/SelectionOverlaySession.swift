import AppKit

@MainActor
final class SelectionOverlaySession {
    private static let minimumWidth = 160
    private static let minimumHeight = 100

    private let driver: WacomDriverClient
    private let tablet: TabletInfo
    private let output: (String) -> Void
    private let requestedTargetScreen: NSScreen?

    private var window: NSWindow?
    private var targetScreen: NSScreen?
    private var fullDisplayRectangle: ScreenRectangle?
    private var displayBounds: CGRect?
    private var completionError: Error?
    private var hasFinished = false
    private var stopApplicationOnFinish = false
    private var completion: ((Result<Void, Error>) -> Void)?

    init(
        driver: WacomDriverClient,
        tablet: TabletInfo,
        targetScreen: NSScreen? = nil,
        output: @escaping (String) -> Void
    ) {
        self.driver = driver
        self.tablet = tablet
        requestedTargetScreen = targetScreen
        self.output = output
    }

    func run() throws {
        try start(stopApplicationOnFinish: true)
        NSApplication.shared.run()

        if let completionError {
            throw completionError
        }
    }

    func start(completion: @escaping (Result<Void, Error>) -> Void) throws {
        self.completion = completion
        try start(stopApplicationOnFinish: false)
    }

    func dismissForReactivation() {
        guard !hasFinished else { return }
        output("Selection restarted from the global shortcut.")
        finish()
    }

    func dismissForDisplayChange() {
        guard !hasFinished else { return }
        output("Selection discarded because the display configuration changed.")
        finish()
    }

    private func start(stopApplicationOnFinish: Bool) throws {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            throw MappingError.invalidArguments(
                "The selector requires its macOS app bundle. Run `./Scripts/run-selector.sh` from the project directory."
            )
        }

        self.stopApplicationOnFinish = stopApplicationOnFinish

        let screen = requestedTargetScreen ?? screenContainingPointer()
        let displayBounds = try DisplayCoordinateConverter.displayBounds(for: screen)
        let fullRectangle = try ScreenRectangle(displayBounds: displayBounds)

        self.targetScreen = screen
        self.displayBounds = displayBounds
        fullDisplayRectangle = fullRectangle

        try driver.mapAbsoluteTransducers(of: tablet, to: fullRectangle)
        output("Selection mapping reset to full display: \(fullRectangle)")

        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        showOverlay(on: screen)
        application.activate(ignoringOtherApps: true)
        NSRunningApplication.current.activate(options: [.activateAllWindows])
    }

    private func showOverlay(on screen: NSScreen) {
        let window = SelectionOverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.acceptsMouseMovedEvents = true
        window.ignoresMouseEvents = false
        window.setFrame(screen.frame, display: true)

        let view = SelectionOverlayView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.autoresizingMask = [.width, .height]
        view.rectangleConverter = { [weak self, weak view] rectangle in
            guard let self, let view, let displayBounds = self.displayBounds else { return nil }
            return try? DisplayCoordinateConverter.wacomRectangle(
                from: rectangle,
                overlayBounds: view.bounds,
                displayBounds: displayBounds
            )
        }
        view.onCommit = { [weak self, weak view] rectangle in
            guard let self, let view else { return "Selection is unavailable" }
            return self.commit(rectangle, overlayBounds: view.bounds)
        }
        view.onCancel = { [weak self] in
            self?.cancel()
        }

        window.contentView = view
        self.window = window
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        window.makeFirstResponder(view)
    }

    private func commit(_ localRectangle: CGRect, overlayBounds: CGRect) -> String? {
        guard let displayBounds, let fullDisplayRectangle else {
            return "Display coordinates are unavailable"
        }

        do {
            let mapping = try DisplayCoordinateConverter.wacomRectangle(
                from: localRectangle,
                overlayBounds: overlayBounds,
                displayBounds: displayBounds
            )
            guard mapping.width >= Self.minimumWidth, mapping.height >= Self.minimumHeight else {
                return "Selection must be at least \(Self.minimumWidth) × \(Self.minimumHeight)"
            }

            window?.orderOut(nil)
            do {
                try driver.mapAbsoluteTransducers(of: tablet, to: mapping)
                output("Applied selected mapping: \(mapping)")
                finish()
            } catch {
                _ = try? driver.mapAbsoluteTransducers(of: tablet, to: fullDisplayRectangle)
                completionError = error
                finish()
            }
            return nil
        } catch {
            return String(describing: error)
        }
    }

    private func cancel() {
        guard let fullDisplayRectangle else {
            completionError = MappingError.invalidRectangle("Full-display recovery mapping is unavailable.")
            finish()
            return
        }

        window?.orderOut(nil)
        do {
            try driver.mapAbsoluteTransducers(of: tablet, to: fullDisplayRectangle)
            output("Selection cancelled; full-display mapping restored: \(fullDisplayRectangle)")
        } catch {
            completionError = error
        }
        finish()
    }

    private func finish() {
        guard !hasFinished else { return }
        hasFinished = true
        window?.orderOut(nil)
        window = nil

        let result: Result<Void, Error> = if let completionError {
            .failure(completionError)
        } else {
            .success(())
        }
        let completion = self.completion
        self.completion = nil
        completion?(result)

        if stopApplicationOnFinish {
            NSApplication.shared.stop(nil)
            if let event = NSEvent.otherEvent(
                with: .applicationDefined,
                location: .zero,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 0,
                data1: 0,
                data2: 0
            ) {
                NSApplication.shared.postEvent(event, atStart: false)
            }
        }
    }

    private func screenContainingPointer() -> NSScreen {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }
}
