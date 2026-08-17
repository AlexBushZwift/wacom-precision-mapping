import AppKit

@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let currentMappingItem = NSMenuItem(title: "Current Mapping: —", action: nil, keyEquivalent: "")
    private let currentMapping: () -> String
    private let selectMapping: () -> Void
    private let resetMapping: () -> Void
    private let quit: () -> Void

    init(
        currentMapping: @escaping () -> String,
        selectMapping: @escaping () -> Void,
        resetMapping: @escaping () -> Void,
        quit: @escaping () -> Void
    ) {
        self.currentMapping = currentMapping
        self.selectMapping = selectMapping
        self.resetMapping = resetMapping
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
        currentMappingItem.title = "Current Mapping: \(currentMapping())"
    }

    func invalidate() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    @objc private func selectMappingArea() {
        selectMapping()
    }

    @objc private func resetToFullDisplay() {
        resetMapping()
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
