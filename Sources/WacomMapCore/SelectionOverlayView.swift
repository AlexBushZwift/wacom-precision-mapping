import AppKit

@MainActor
final class SelectionOverlayView: NSView {
    var rectangleConverter: ((CGRect) -> ScreenRectangle?)?
    var onCommit: ((CGRect) -> String?)?
    var onCancel: (() -> Void)?

    private var dragOrigin: CGPoint?
    private var currentPoint: CGPoint?
    private var selectionRectangle: CGRect?
    private var rejectionMessage: String?

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        let point = clamped(convert(event.locationInWindow, from: nil))
        dragOrigin = point
        currentPoint = point
        selectionRectangle = nil
        rejectionMessage = nil
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragOrigin else { return }
        let point = clamped(convert(event.locationInWindow, from: nil))
        currentPoint = point
        selectionRectangle = SelectionGeometry.rectangle(
            from: dragOrigin,
            to: point,
            inside: bounds,
            lockAspectRatio: !event.modifierFlags.contains(.option)
        )
        rejectionMessage = nil
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let dragOrigin else { return }
        let point = clamped(convert(event.locationInWindow, from: nil))
        let rectangle = SelectionGeometry.rectangle(
            from: dragOrigin,
            to: point,
            inside: bounds,
            lockAspectRatio: !event.modifierFlags.contains(.option)
        )

        self.dragOrigin = nil
        currentPoint = nil

        guard rectangle.width > 0, rectangle.height > 0 else {
            selectionRectangle = nil
            rejectionMessage = "Drag to select an area"
            needsDisplay = true
            return
        }

        if let message = onCommit?(rectangle) {
            selectionRectangle = nil
            rejectionMessage = message
            needsDisplay = true
        }
    }

    override func flagsChanged(with event: NSEvent) {
        guard let dragOrigin, let currentPoint else { return }
        selectionRectangle = SelectionGeometry.rectangle(
            from: dragOrigin,
            to: currentPoint,
            inside: bounds,
            lockAspectRatio: !event.modifierFlags.contains(.option)
        )
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let mask = NSBezierPath(rect: bounds)
        if let selectionRectangle {
            mask.appendRect(selectionRectangle)
            mask.windingRule = .evenOdd
        }
        NSColor.black.withAlphaComponent(0.38).setFill()
        mask.fill()

        if let selectionRectangle {
            let border = NSBezierPath(rect: selectionRectangle.insetBy(dx: 1, dy: 1))
            border.lineWidth = 2
            NSColor.white.withAlphaComponent(0.95).setStroke()
            border.stroke()

            if let rectangle = rectangleConverter?(selectionRectangle) {
                drawPill(
                    "\(rectangle.width) × \(rectangle.height)",
                    centeredAt: CGPoint(x: selectionRectangle.midX, y: selectionRectangle.midY),
                    color: NSColor.black.withAlphaComponent(0.78)
                )
            }
        } else {
            drawPill(
                "Drag to select  •  Esc to cancel  •  Hold Option for freeform",
                centeredAt: CGPoint(x: bounds.midX, y: bounds.maxY - 54),
                color: NSColor.black.withAlphaComponent(0.72)
            )
        }

        if let rejectionMessage {
            drawPill(
                rejectionMessage,
                centeredAt: CGPoint(x: bounds.midX, y: bounds.maxY - 96),
                color: NSColor.systemRed.withAlphaComponent(0.88)
            )
        }
    }

    private func clamped(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(point.x, bounds.minX), bounds.maxX),
            y: min(max(point.y, bounds.minY), bounds.maxY)
        )
    }

    private func drawPill(_ text: String, centeredAt center: CGPoint, color: NSColor) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let textSize = attributed.size()
        let pillSize = CGSize(width: textSize.width + 24, height: textSize.height + 14)
        let x = min(max(center.x - pillSize.width / 2, bounds.minX + 8), bounds.maxX - pillSize.width - 8)
        let y = min(max(center.y - pillSize.height / 2, bounds.minY + 8), bounds.maxY - pillSize.height - 8)
        let pillRect = CGRect(origin: CGPoint(x: x, y: y), size: pillSize)

        color.setFill()
        NSBezierPath(roundedRect: pillRect, xRadius: 7, yRadius: 7).fill()
        attributed.draw(
            at: CGPoint(
                x: pillRect.midX - textSize.width / 2,
                y: pillRect.midY - textSize.height / 2
            )
        )
    }
}

@MainActor
final class SelectionOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
