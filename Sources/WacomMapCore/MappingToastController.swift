import AppKit

@MainActor
final class MappingToastController {
    private static let visibleNanoseconds: UInt64 = 900_000_000
    private static let fadeNanoseconds: UInt64 = 300_000_000

    private var window: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(_ message: String, on screen: NSScreen) {
        dismissTask?.cancel()
        window?.orderOut(nil)

        let label = NSTextField(labelWithString: message)
        label.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1

        let measuredWidth = ceil(label.intrinsicContentSize.width) + 34
        let size = CGSize(width: min(max(measuredWidth, 180), 440), height: 42)
        let frame = CGRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.maxY - size.height - 56,
            width: size.width,
            height: size.height
        )
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)

        let content = NSView(frame: CGRect(origin: .zero, size: size))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.82).cgColor
        content.layer?.cornerRadius = 11
        content.layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        content.layer?.borderWidth = 0.5

        label.frame = CGRect(x: 17, y: 11, width: size.width - 34, height: 20)
        content.addSubview(label)
        panel.contentView = content
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }

        window = panel
        dismissTask = Task { @MainActor [weak self, weak panel] in
            try? await Task.sleep(nanoseconds: Self.visibleNanoseconds)
            guard !Task.isCancelled, let panel else { return }
            NSAnimationContext.beginGrouping()
            NSAnimationContext.current.duration = 0.25
            panel.animator().alphaValue = 0
            NSAnimationContext.endGrouping()
            try? await Task.sleep(nanoseconds: Self.fadeNanoseconds)
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
            if self?.window === panel {
                self?.window = nil
            }
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        window?.orderOut(nil)
        window = nil
    }
}
