import AppKit

@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let currentMappingItem = NSMenuItem(title: "Current Mapping: —", action: nil, keyEquivalent: "")
    private let currentMapping: () async -> String
    private let selectMapping: () -> Void
    private let resetMapping: () -> Void
    private let restartDriver: () -> Void
    private let quit: () -> Void
    private var mappingRefreshTask: Task<Void, Never>?

    init(
        currentMapping: @escaping () async -> String,
        selectMapping: @escaping () -> Void,
        resetMapping: @escaping () -> Void,
        restartDriver: @escaping () -> Void,
        quit: @escaping () -> Void
    ) {
        self.currentMapping = currentMapping
        self.selectMapping = selectMapping
        self.resetMapping = resetMapping
        self.restartDriver = restartDriver
        self.quit = quit
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        statusItem.isVisible = true

        if let button = statusItem.button {
            if let image = NSImage(
                systemSymbolName: "scope",
                accessibilityDescription: "Precision Mapping"
            ) {
                image.isTemplate = true
                button.image = image
                button.imagePosition = .imageOnly
            } else {
                button.title = "⌖"
            }
            button.toolTip = "Precision Mapping"
        }

        let menu = NSMenu(title: "Precision Mapping")
        menu.delegate = self
        menu.addItem(menuItem(
            title: "Select Mapping Area…",
            action: #selector(selectMappingArea),
            keyEquivalent: "p",
            modifiers: [.control, .option, .command]
        ))
        menu.addItem(menuItem(
            title: "Reset to Full Display",
            action: #selector(resetToFullDisplay)
        ))
        menu.addItem(menuItem(
            title: "Restart Wacom Driver",
            action: #selector(restartWacomDriver)
        ))
        menu.addItem(.separator())
        currentMappingItem.isEnabled = false
        menu.addItem(currentMappingItem)
        menu.addItem(.separator())
        menu.addItem(menuItem(
            title: "Quit Precision Mapping",
            action: #selector(quitApplication),
            keyEquivalent: "q",
            modifiers: [.command]
        ))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        mappingRefreshTask?.cancel()
        currentMappingItem.title = "Current Mapping: Checking…"
        mappingRefreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let description = await self.currentMapping()
            guard !Task.isCancelled else { return }
            self.currentMappingItem.title = "Current Mapping: \(description)"
        }
    }

    func invalidate() {
        mappingRefreshTask?.cancel()
        mappingRefreshTask = nil
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    @objc private func selectMappingArea() {
        selectMapping()
    }

    @objc private func resetToFullDisplay() {
        resetMapping()
    }

    @objc private func restartWacomDriver() {
        restartDriver()
    }

    @objc private func quitApplication() {
        quit()
    }

    private func menuItem(
        title: String,
        action: Selector,
        keyEquivalent: String = "",
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}
