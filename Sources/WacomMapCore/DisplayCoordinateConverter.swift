import AppKit
import CoreGraphics

enum DisplayCoordinateConverter {
    static func displayID(for screen: NSScreen) throws -> CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let number = screen.deviceDescription[key] as? NSNumber else {
            throw MappingError.invalidRectangle("The selected display has no Core Graphics display ID.")
        }
        return CGDirectDisplayID(number.uint32Value)
    }

    static func displayBounds(for screen: NSScreen) throws -> CGRect {
        let displayID = try displayID(for: screen)
        guard displayID != kCGNullDirectDisplay, CGDisplayIsOnline(displayID) != 0 else {
            throw MappingError.invalidRectangle("The selected display is no longer online.")
        }
        return CGDisplayBounds(displayID)
    }

    static func fullDisplayRectangle(for screen: NSScreen) throws -> ScreenRectangle {
        try ScreenRectangle(displayBounds: displayBounds(for: screen))
    }

    /// Converts a bottom-left-origin overlay rectangle into Wacom's top-left-origin
    /// global desktop coordinate space. Wacom uses Quartz desktop coordinates, not
    /// Retina backing pixels, so the scale is between overlay points and CG bounds.
    static func wacomRectangle(
        from localRectangle: CGRect,
        overlayBounds: CGRect,
        displayBounds: CGRect
    ) throws -> ScreenRectangle {
        let overlayBounds = overlayBounds.standardized
        let local = localRectangle.standardized.intersection(overlayBounds)
        guard !local.isNull, local.width > 0, local.height > 0,
              overlayBounds.width > 0, overlayBounds.height > 0
        else {
            throw MappingError.invalidRectangle("The selected rectangle is empty or outside the display.")
        }

        let scaleX = displayBounds.width / overlayBounds.width
        let scaleY = displayBounds.height / overlayBounds.height
        let left = floor(displayBounds.minX + (local.minX - overlayBounds.minX) * scaleX)
        let right = ceil(displayBounds.minX + (local.maxX - overlayBounds.minX) * scaleX)
        let top = floor(displayBounds.minY + (overlayBounds.maxY - local.maxY) * scaleY)
        let bottom = ceil(displayBounds.minY + (overlayBounds.maxY - local.minY) * scaleY)

        return try ScreenRectangle(
            left: Int(left),
            top: Int(top),
            right: Int(right),
            bottom: Int(bottom)
        )
    }
}
