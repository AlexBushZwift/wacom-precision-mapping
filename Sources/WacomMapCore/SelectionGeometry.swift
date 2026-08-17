import CoreGraphics

enum SelectionGeometry {
    static let tabletAspectRatio: CGFloat = 8.0 / 5.0

    static func rectangle(
        from origin: CGPoint,
        to current: CGPoint,
        inside bounds: CGRect,
        lockAspectRatio: Bool,
        aspectRatio: CGFloat = tabletAspectRatio
    ) -> CGRect {
        let bounds = bounds.standardized
        let origin = CGPoint(
            x: min(max(origin.x, bounds.minX), bounds.maxX),
            y: min(max(origin.y, bounds.minY), bounds.maxY)
        )
        let current = CGPoint(
            x: min(max(current.x, bounds.minX), bounds.maxX),
            y: min(max(current.y, bounds.minY), bounds.maxY)
        )

        let deltaX = current.x - origin.x
        let deltaY = current.y - origin.y
        let growsRight = deltaX >= 0
        let growsUp = deltaY >= 0
        let availableWidth = growsRight ? bounds.maxX - origin.x : origin.x - bounds.minX
        let availableHeight = growsUp ? bounds.maxY - origin.y : origin.y - bounds.minY

        var width = abs(deltaX)
        var height = abs(deltaY)

        if lockAspectRatio, aspectRatio > 0, width > 0 || height > 0 {
            if height == 0 || width / max(height, .leastNonzeroMagnitude) >= aspectRatio {
                height = width / aspectRatio
            } else {
                width = height * aspectRatio
            }

            let scale = min(
                1,
                width > 0 ? availableWidth / width : 1,
                height > 0 ? availableHeight / height : 1
            )
            width *= max(0, scale)
            height *= max(0, scale)
        } else {
            width = min(width, availableWidth)
            height = min(height, availableHeight)
        }

        return CGRect(
            x: growsRight ? origin.x : origin.x - width,
            y: growsUp ? origin.y : origin.y - height,
            width: width,
            height: height
        ).standardized
    }
}
