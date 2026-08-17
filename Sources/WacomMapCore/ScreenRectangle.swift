import CoreGraphics
import Foundation

struct ScreenRectangle: Equatable, CustomStringConvertible {
    var left: Int
    var top: Int
    var right: Int
    var bottom: Int

    var width: Int { right - left }
    var height: Int { bottom - top }

    var description: String {
        "\(width) x \(height) @ (\(left), \(top)) [left=\(left), top=\(top), right=\(right), bottom=\(bottom)]"
    }

    init(left: Int, top: Int, right: Int, bottom: Int) throws {
        guard right > left, bottom > top else {
            throw MappingError.invalidRectangle(
                "Rectangle must have positive width and height; got [\(left), \(top), \(right), \(bottom)]"
            )
        }

        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }

    init(displayBounds: CGRect) throws {
        let bounds = displayBounds.integral
        try self.init(
            left: Int(bounds.minX),
            top: Int(bounds.minY),
            right: Int(bounds.maxX),
            bottom: Int(bounds.maxY)
        )
    }

    func centered(fraction: Double) throws -> ScreenRectangle {
        guard fraction > 0, fraction <= 1 else {
            throw MappingError.invalidRectangle("Center fraction must be in the range (0, 1]")
        }

        let insetX = Double(width) * (1 - fraction) / 2
        let insetY = Double(height) * (1 - fraction) / 2

        return try ScreenRectangle(
            left: Int((Double(left) + insetX).rounded()),
            top: Int((Double(top) + insetY).rounded()),
            right: Int((Double(right) - insetX).rounded()),
            bottom: Int((Double(bottom) - insetY).rounded())
        )
    }
}

/// Wacom's `pMapScreenArea` uses the legacy QuickDraw rectangle payload.
/// Field order is top, left, bottom, right and each field is a signed 16-bit integer.
struct QuickDrawRectangle: Equatable {
    var top: Int16
    var left: Int16
    var bottom: Int16
    var right: Int16

    init(_ rectangle: ScreenRectangle) throws {
        guard
            let top = Int16(exactly: rectangle.top),
            let left = Int16(exactly: rectangle.left),
            let bottom = Int16(exactly: rectangle.bottom),
            let right = Int16(exactly: rectangle.right)
        else {
            throw MappingError.coordinateOutOfRange(rectangle.description)
        }

        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    func screenRectangle() throws -> ScreenRectangle {
        try ScreenRectangle(
            left: Int(left),
            top: Int(top),
            right: Int(right),
            bottom: Int(bottom)
        )
    }
}
