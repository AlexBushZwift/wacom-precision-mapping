import AppKit
import CoreGraphics

struct DisplayTargetSnapshot: Equatable {
    let id: CGDirectDisplayID
    let bounds: CGRect
}

enum DisplayTargetResolver {
    static func displayID(
        from candidates: [DisplayTargetSnapshot],
        currentMapping: ScreenRectangle?,
        pointerDisplayID: CGDirectDisplayID?,
        preferredDisplayID: CGDirectDisplayID? = nil,
        preferPointerDisplay: Bool = false
    ) -> CGDirectDisplayID? {
        guard !candidates.isEmpty else { return nil }

        if let preferredDisplayID,
           candidates.contains(where: { $0.id == preferredDisplayID }) {
            return preferredDisplayID
        }

        // Display Toggle's selected slot is not readable: Wacom documents
        // pMapDisplayNum as write-only, and pMapScreenArea can continue to
        // report the global Desktop slot after Toggle moves the cursor. For a
        // user-initiated selection, the pointer is therefore the best signal.
        if preferPointerDisplay,
           let pointerDisplayID,
           candidates.contains(where: { $0.id == pointerDisplayID }) {
            return pointerDisplayID
        }

        if let currentMapping {
            let mappingBounds = CGRect(
                x: currentMapping.left,
                y: currentMapping.top,
                width: currentMapping.width,
                height: currentMapping.height
            )
            let mappingArea = mappingBounds.width * mappingBounds.height
            if mappingArea > 0 {
                let containingDisplays = candidates.filter { candidate in
                    let overlap = candidate.bounds.intersection(mappingBounds)
                    guard !overlap.isNull else { return false }
                    return overlap.width * overlap.height >= mappingArea * 0.98
                }

                if containingDisplays.count == 1 {
                    return containingDisplays[0].id
                }
                if let pointerDisplayID,
                   containingDisplays.contains(where: { $0.id == pointerDisplayID }) {
                    return pointerDisplayID
                }
            }
        }

        if let pointerDisplayID,
           candidates.contains(where: { $0.id == pointerDisplayID }) {
            return pointerDisplayID
        }
        return candidates[0].id
    }

    @MainActor
    static func screen(
        currentMapping: ScreenRectangle?,
        preferredDisplayID: CGDirectDisplayID? = nil,
        preferPointerDisplay: Bool = false
    ) throws -> NSScreen {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            throw MappingError.invalidRectangle("No online display was found.")
        }

        let screenPairs = try screens.map { screen in
            let id = try DisplayCoordinateConverter.displayID(for: screen)
            return (screen, DisplayTargetSnapshot(
                id: id,
                bounds: try DisplayCoordinateConverter.displayBounds(for: screen)
            ))
        }
        let pointer = NSEvent.mouseLocation
        let pointerScreen = screens.first(where: { NSMouseInRect(pointer, $0.frame, false) })
            ?? NSScreen.main
            ?? screens[0]
        let pointerDisplayID = try? DisplayCoordinateConverter.displayID(for: pointerScreen)
        let targetID = displayID(
            from: screenPairs.map(\.1),
            currentMapping: currentMapping,
            pointerDisplayID: pointerDisplayID,
            preferredDisplayID: preferredDisplayID,
            preferPointerDisplay: preferPointerDisplay
        )

        return screenPairs.first(where: { $0.1.id == targetID })?.0 ?? pointerScreen
    }
}
