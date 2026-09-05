import AppKit

@MainActor
final class HotKeyApplicationController: NSObject, NSApplicationDelegate {
    private let driver: WacomDriverClient
    private let requestedTabletIndex: Int?
    private let output: (String) -> Void

    private var hotKeyManager: GlobalHotKeyManager?
    private var statusMenu: StatusMenuController?
    private var activeOverlay: SelectionOverlaySession?
    private var activeDisplayID: CGDirectDisplayID?
    private var displayObserver: NSObjectProtocol?
    private var displayRefreshTask: Task<Void, Never>?
    private var selectorRetryTask: Task<Void, Never>?
    private var driverRestartTask: Task<Void, Never>?
    private var signalMonitor: TerminationSignalMonitor?
    private var applicationToRestoreAfterSelection: NSRunningApplication?
    private var lastExternalApplication: NSRunningApplication?
    private var isReplacingOverlay = false
    private let toast = MappingToastController()
    private var isTerminating = false

    init(
        driver: WacomDriverClient,
        requestedTabletIndex: Int?,
        output: @escaping (String) -> Void
    ) {
        self.driver = driver
        self.requestedTabletIndex = requestedTabletIndex
        self.output = output
    }

    func run() throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        application.delegate = self
        application.finishLaunching()

        do {
            let fullRectangle = try restoreFullDisplayMapping()
            output("Launch mapping reset to full display: \(fullRectangle)")
        } catch {
            output("Launch mapping unavailable; remaining active for recovery: \(error)")
        }

        hotKeyManager = try GlobalHotKeyManager { [weak self] in
            self?.activateSelector()
        }
        statusMenu = StatusMenuController(
            currentMapping: { [weak self] in await self?.currentMappingDescription() ?? "Unavailable" },
            selectMapping: { [weak self] in self?.activateSelector() },
            resetMapping: { [weak self] in self?.resetToFullDisplay() },
            restartDriver: { [weak self] in self?.restartWacomDriver() },
            quit: { [weak self] in self?.terminateSafely() }
        )
        output("Precision Mapping menu-bar item installed.")
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.displayConfigurationChanged()
            }
        }
        lastExternalApplication = NSWorkspace.shared.frontmostApplication
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(applicationDidActivate),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        signalMonitor = TerminationSignalMonitor { [weak self] in
            self?.terminateSafely()
        }
        output("Precision Mapping is listening for \(GlobalHotKeyManager.displayShortcut).")
        application.run()
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !isTerminating else { return }
        isTerminating = true
        isReplacingOverlay = true
        displayRefreshTask?.cancel()
        displayRefreshTask = nil
        selectorRetryTask?.cancel()
        selectorRetryTask = nil
        driverRestartTask?.cancel()
        driverRestartTask = nil
        if let displayObserver {
            NotificationCenter.default.removeObserver(displayObserver)
            self.displayObserver = nil
        }
        NSWorkspace.shared.notificationCenter.removeObserver(
            self,
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        toast.dismiss()
        signalMonitor?.invalidate()
        signalMonitor = nil
        hotKeyManager?.invalidate()
        hotKeyManager = nil
        statusMenu?.invalidate()
        statusMenu = nil
        activeOverlay?.dismissForReactivation()
        activeOverlay = nil
        activeDisplayID = nil

        do {
            let fullRectangle = try restoreFullDisplayMapping()
            output("Quit mapping restored to full display: \(fullRectangle)")
        } catch {
            output("Could not restore full-display mapping while quitting: \(error)")
        }
        restoreSelectionFocus()
    }

    private func activateSelector(
        preferredDisplayID: CGDirectDisplayID? = nil,
        afterDisplayChange: Bool = false,
        retryAttempt: Int = 0
    ) {
        if retryAttempt == 0 {
            selectorRetryTask?.cancel()
            selectorRetryTask = nil
        }
        let isRestart = activeOverlay != nil || isReplacingOverlay
        if !isRestart {
            captureSelectionFocus()
        }
        isReplacingOverlay = true
        displayRefreshTask?.cancel()
        displayRefreshTask = nil
        activeOverlay?.dismissForReactivation()
        activeOverlay = nil
        activeDisplayID = nil

        let tablet: TabletInfo
        let screen: NSScreen
        do {
            try driver.requestAutomationPermissionIfNeeded()
            tablet = try driver.connectedTablet(requestedIndex: requestedTabletIndex)
            screen = try targetScreen(
                for: tablet,
                preferredDisplayID: preferredDisplayID,
                preferPointerDisplay: true
            )
            activeDisplayID = try DisplayCoordinateConverter.displayID(for: screen)
        } catch {
            isReplacingOverlay = false
            present(error)
            restoreSelectionFocus()
            return
        }

        let session = SelectionOverlaySession(
            driver: driver,
            tablet: tablet,
            targetScreen: screen,
            output: output
        )
        activeOverlay = session

        do {
            try session.start { [weak self, weak session] result in
                guard let self, self.activeOverlay === session else { return }
                self.activeOverlay = nil
                self.activeDisplayID = nil
                if case .failure(let error) = result {
                    self.present(error)
                }
                if !self.isReplacingOverlay {
                    self.restoreSelectionFocus()
                }
            }
            showTargetToast(on: screen, afterDisplayChange: afterDisplayChange)
            isReplacingOverlay = false
        } catch {
            activeOverlay = nil
            activeDisplayID = nil
            if scheduleSelectorRetry(
                after: error,
                preferredDisplayID: preferredDisplayID,
                afterDisplayChange: afterDisplayChange,
                retryAttempt: retryAttempt
            ) {
                return
            }
            isReplacingOverlay = false
            _ = try? restoreFullDisplayMapping(preferredDisplayID: preferredDisplayID)
            present(error)
            restoreSelectionFocus()
        }
    }

    @discardableResult
    private func restoreFullDisplayMapping(
        preferredDisplayID: CGDirectDisplayID? = nil
    ) throws -> ScreenRectangle {
        let tablet = try driver.connectedTablet(requestedIndex: requestedTabletIndex)
        let screen = try targetScreen(for: tablet, preferredDisplayID: preferredDisplayID)
        let displayBounds = try DisplayCoordinateConverter.displayBounds(for: screen)
        let fullRectangle = try ScreenRectangle(displayBounds: displayBounds)
        try driver.mapAbsoluteTransducers(of: tablet, to: fullRectangle)
        return fullRectangle
    }

    private func targetScreen(
        for tablet: TabletInfo,
        preferredDisplayID: CGDirectDisplayID? = nil,
        preferPointerDisplay: Bool = false
    ) throws -> NSScreen {
        let currentMapping = try? driver.transducers(for: tablet)
            .first(where: \.isAbsolute)?
            .screenArea
        return try DisplayTargetResolver.screen(
            currentMapping: currentMapping,
            preferredDisplayID: preferredDisplayID,
            preferPointerDisplay: preferPointerDisplay
        )
    }

    private func displayConfigurationChanged() {
        guard !isTerminating else { return }

        selectorRetryTask?.cancel()
        selectorRetryTask = nil

        guard let activeOverlay else {
            if let tablet = try? driver.connectedTablet(requestedIndex: requestedTabletIndex),
               let screen = try? targetScreen(for: tablet) {
                toast.show("Displays updated · \(screen.localizedName)", on: screen)
            }
            return
        }

        let previousDisplayID = activeDisplayID
        isReplacingOverlay = true
        activeOverlay.dismissForDisplayChange()
        self.activeOverlay = nil
        activeDisplayID = nil
        toast.dismiss()

        displayRefreshTask?.cancel()
        displayRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self, !self.isTerminating else { return }
            self.activateSelector(
                preferredDisplayID: previousDisplayID,
                afterDisplayChange: true
            )
        }
    }

    private func showTargetToast(on screen: NSScreen, afterDisplayChange: Bool) {
        let dimensions: String
        if let bounds = try? DisplayCoordinateConverter.displayBounds(for: screen) {
            dimensions = " · \(Int(bounds.width))×\(Int(bounds.height))"
        } else {
            dimensions = ""
        }
        let prefix = afterDisplayChange ? "Display changed · " : "Selecting "
        toast.show("\(prefix)\(screen.localizedName)\(dimensions)", on: screen)
    }

    private func resetToFullDisplay() {
        let applicationToRestore = currentExternalApplication()
        isReplacingOverlay = true
        activeOverlay?.dismissForReactivation()
        activeOverlay = nil
        activeDisplayID = nil

        do {
            try driver.requestAutomationPermissionIfNeeded()
            let tablet = try driver.connectedTablet(requestedIndex: requestedTabletIndex)
            let screen = try targetScreen(for: tablet)
            let bounds = try DisplayCoordinateConverter.displayBounds(for: screen)
            let fullRectangle = try ScreenRectangle(displayBounds: bounds)
            try driver.mapAbsoluteTransducers(of: tablet, to: fullRectangle)
            toast.show(
                "Full mapping · \(screen.localizedName) · \(Int(bounds.width))×\(Int(bounds.height))",
                on: screen
            )
            output("Menu reset mapping to full display: \(fullRectangle)")
        } catch {
            present(error)
        }
        isReplacingOverlay = false
        restoreFocus(to: applicationToRestore)
    }

    private func restartWacomDriver() {
        guard driverRestartTask == nil, !isTerminating else { return }

        let applicationToRestore = currentExternalApplication()
        isReplacingOverlay = true
        activeOverlay?.dismissForReactivation()
        activeOverlay = nil
        activeDisplayID = nil

        let screen = NSScreen.main ?? NSScreen.screens.first
        if let screen {
            toast.show("Restarting Wacom driver…", on: screen)
        }
        output("Restarting Wacom driver service.")

        driverRestartTask = Task { @MainActor [weak self] in
            let failure = await Task.detached(priority: .userInitiated) {
                do {
                    try WacomDriverRestarter().restart()
                    return nil as String?
                } catch {
                    return String(describing: error)
                }
            }.value

            guard let self, !self.isTerminating else { return }
            self.driverRestartTask = nil
            self.isReplacingOverlay = false

            if let failure {
                self.present(MappingError.driverRestart(failure))
            } else {
                if let screen {
                    self.toast.show("Wacom driver restarted", on: screen)
                }
                self.output("Wacom driver service restarted.")
            }
            self.restoreFocus(to: applicationToRestore)
        }
    }

    private func currentMappingDescription() async -> String {
        let requestedTabletIndex = requestedTabletIndex
        return await Task.detached(priority: .utility) {
            do {
                let driver = try WacomDriverClient(timeoutSeconds: 1)
                let tablet = try driver.connectedTablet(requestedIndex: requestedTabletIndex)
                guard let mapping = try driver.transducers(for: tablet)
                        .first(where: \.isAbsolute)?
                        .screenArea
                else {
                    return "Unavailable"
                }
                return "\(mapping.width) × \(mapping.height) @ (\(mapping.left), \(mapping.top))"
            } catch MappingError.noConnectedTablet {
                return "No tablet connected"
            } catch {
                return "Unavailable"
            }
        }.value
    }

    @objc private func applicationDidActivate(_ notification: Notification) {
        guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
            as? NSRunningApplication,
              application.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else {
            return
        }
        lastExternalApplication = application
    }

    private func present(_ error: Error) {
        let errorDescription = String(describing: error)
        output("Selector error: \(errorDescription)")
        NSApplication.shared.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Precision Mapping encountered an error"
        alert.informativeText = errorDescription
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func scheduleSelectorRetry(
        after error: Error,
        preferredDisplayID: CGDirectDisplayID?,
        afterDisplayChange: Bool,
        retryAttempt: Int
    ) -> Bool {
        let maximumRetryAttempts = 2
        guard retryAttempt < maximumRetryAttempts, isTransientSelectorError(error) else {
            return false
        }

        let nextAttempt = retryAttempt + 1
        let delay = UInt64(nextAttempt) * 500_000_000
        output(
            "Selector attempt \(nextAttempt) failed; retrying Wacom driver request: \(error)"
        )
        selectorRetryTask?.cancel()
        selectorRetryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, let self, !self.isTerminating else { return }
            self.selectorRetryTask = nil
            self.activateSelector(
                preferredDisplayID: preferredDisplayID,
                afterDisplayChange: afterDisplayChange,
                retryAttempt: nextAttempt
            )
        }
        return true
    }

    private func isTransientSelectorError(_ error: Error) -> Bool {
        guard let mappingError = error as? MappingError else { return false }
        switch mappingError {
        case .appleEvent, .driverReply, .noConnectedTablet:
            return true
        default:
            return false
        }
    }

    private func captureSelectionFocus() {
        guard applicationToRestoreAfterSelection == nil,
              let application = currentExternalApplication()
        else {
            return
        }
        applicationToRestoreAfterSelection = application
    }

    private func currentExternalApplication() -> NSRunningApplication? {
        if let application = NSWorkspace.shared.frontmostApplication,
           application.processIdentifier != ProcessInfo.processInfo.processIdentifier,
           !application.isTerminated {
            return application
        }
        if let application = lastExternalApplication, !application.isTerminated {
            return application
        }
        return nil
    }

    private func restoreSelectionFocus() {
        let application = applicationToRestoreAfterSelection
        applicationToRestoreAfterSelection = nil
        restoreFocus(to: application)
    }

    private func restoreFocus(to application: NSRunningApplication?) {
        guard let application,
              !application.isTerminated,
              application.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else {
            return
        }
        lastExternalApplication = application
        application.activate(options: [.activateAllWindows])
    }

    private func terminateSafely() {
        guard !isTerminating else { return }
        NSApplication.shared.terminate(nil)
    }
}
