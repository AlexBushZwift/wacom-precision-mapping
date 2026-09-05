import AppKit
import Carbon.HIToolbox
import Foundation

struct TabletInfo: Equatable {
    let index: Int
    let name: String
    let model: Int
    let uniqueID: String
    let isConnected: Bool
    let transducerCount: Int
}

struct TransducerInfo: Equatable {
    let index: Int
    let name: String
    let positioningMode: FourCharCode
    let screenArea: ScreenRectangle

    var isAbsolute: Bool { positioningMode == WacomDriverCode.positioningAbsolute }
}

enum WacomDriverCode {
    static let signature = fourCharCode("WaCM")

    static let driver = fourCharCode("Drvr")
    static let tablet = fourCharCode("Tblt")
    static let transducer = fourCharCode("Tran")

    static let name = fourCharCode("pnam")
    static let connected = fourCharCode("Cnct")
    static let tabletModel = fourCharCode("Taml")
    static let tabletUniqueID = fourCharCode("Tuid")
    static let positioningMode = fourCharCode("Pmde")
    static let mapScreenArea = fourCharCode("Smap")
    static let mapDisplayNumber = fourCharCode("MpTp")

    static let positioningAbsolute = fourCharCode("Absl")
}

final class WacomDriverClient {
    private let appleEvents: AppleEventClient

    init(timeoutSeconds: Int32 = 5, requestAutomationPermission: Bool = false) throws {
        let diagnosticBundleID = ProcessInfo.processInfo.environment["WACOM_DRIVER_BUNDLE_ID"]
        appleEvents = try AppleEventClient(
            applicationSignature: WacomDriverCode.signature,
            bundleIdentifier: diagnosticBundleID,
            timeoutSeconds: timeoutSeconds
        )
        if requestAutomationPermission {
            try requestAutomationPermissionIfNeeded()
        }
    }

    func requestAutomationPermissionIfNeeded() throws {
        try appleEvents.requestAutomationPermission()
    }

    func tablets() throws -> [TabletInfo] {
        let count = try elementCount(
            objectClass: WacomDriverCode.tablet,
            container: driverRoute()
        )
        guard count > 0 else { return [] }

        return try (1...count).map { try tablet(at: $0) }
    }

    func tablet(at index: Int) throws -> TabletInfo {
        let route = try tabletRoute(index)
        return TabletInfo(
            index: index,
            name: try stringProperty(WacomDriverCode.name, route: route),
            model: Int(try integerProperty(WacomDriverCode.tabletModel, type: typeSInt16, route: route)),
            uniqueID: try stringProperty(WacomDriverCode.tabletUniqueID, route: route),
            isConnected: try booleanProperty(WacomDriverCode.connected, route: route),
            transducerCount: try elementCount(objectClass: WacomDriverCode.transducer, container: route)
        )
    }

    func connectedTablet(requestedIndex: Int? = nil) throws -> TabletInfo {
        let tablets = try tablets()

        if let requestedIndex {
            guard let tablet = tablets.first(where: {
                $0.index == requestedIndex && $0.isConnected
            }) else {
                throw MappingError.invalidArguments(
                    "Tablet index \(requestedIndex) does not exist or is not connected. Run `wacom-map status` to list tablets."
                )
            }
            guard try transducers(for: tablet).contains(where: \.isAbsolute) else {
                throw MappingError.noConnectedTablet
            }
            return tablet
        }

        let candidates = try tablets.filter { tablet in
            guard tablet.isConnected else { return false }
            return try transducers(for: tablet).contains(where: \.isAbsolute)
        }
        guard !candidates.isEmpty else { throw MappingError.noConnectedTablet }
        guard candidates.count == 1 else {
            throw MappingError.tooManyConnectedTablets(candidates)
        }
        return candidates[0]
    }

    func transducers(for tablet: TabletInfo) throws -> [TransducerInfo] {
        guard tablet.transducerCount > 0 else { return [] }

        return try (1...tablet.transducerCount).map { index in
            let route = try transducerRoute(tablet: tablet.index, transducer: index)
            return TransducerInfo(
                index: index,
                name: try stringProperty(WacomDriverCode.name, route: route),
                positioningMode: try enumProperty(WacomDriverCode.positioningMode, route: route),
                screenArea: try rectangleProperty(WacomDriverCode.mapScreenArea, route: route)
            )
        }
    }

    @discardableResult
    func mapAbsoluteTransducers(of tablet: TabletInfo, to rectangle: ScreenRectangle) throws -> [TransducerInfo] {
        let before = try transducers(for: tablet)
        let targets = before.filter(\.isAbsolute)
        guard !targets.isEmpty else {
            throw MappingError.noConnectedTablet
        }

        var payload = try QuickDrawRectangle(rectangle)
        for transducer in targets {
            let route = try transducerRoute(tablet: tablet.index, transducer: transducer.index)
            // Wacom Display Toggle can leave a display-specific mapping slot active.
            // Those slots reassert their full-display rectangle and discard Smap writes.
            // Slot 0 is the global/Desktop mapping record and accepts arbitrary rectangles.
            var displayNumber: UInt32 = 0
            try setProperty(
                WacomDriverCode.mapDisplayNumber,
                type: typeUInt32,
                value: &displayNumber,
                route: route
            )
            try setProperty(
                WacomDriverCode.mapScreenArea,
                type: typeQDRectangle,
                value: &payload,
                route: route
            )
        }

        let after = try transducers(for: tablet)
        for transducer in after where targets.contains(where: { $0.index == transducer.index }) {
            guard transducer.screenArea == rectangle else {
                throw MappingError.driverReply(
                    "The driver accepted the mapping request but readback for transducer \(transducer.index) was \(transducer.screenArea), expected \(rectangle)."
                )
            }
        }
        return after
    }

    private func driverRoute() throws -> NSAppleEventDescriptor {
        try appleEvents.objectSpecifier(
            objectClass: WacomDriverCode.driver,
            key: appleEvents.uint32Descriptor(1),
            form: DescType(formAbsolutePosition)
        )
    }

    private func tabletRoute(_ index: Int) throws -> NSAppleEventDescriptor {
        try appleEvents.objectSpecifier(
            objectClass: WacomDriverCode.tablet,
            key: appleEvents.uint32Descriptor(UInt32(index)),
            form: DescType(formAbsolutePosition)
        )
    }

    private func transducerRoute(tablet: Int, transducer: Int) throws -> NSAppleEventDescriptor {
        try appleEvents.objectSpecifier(
            objectClass: WacomDriverCode.transducer,
            key: appleEvents.uint32Descriptor(UInt32(transducer)),
            form: DescType(formAbsolutePosition),
            container: tabletRoute(tablet)
        )
    }

    private func elementCount(objectClass: DescType, container: NSAppleEventDescriptor) throws -> Int {
        let event = appleEvents.event(
            eventClass: AEEventClass(kAECoreSuite),
            eventID: AEEventID(kAECountElements)
        )
        event.setParam(NSAppleEventDescriptor(typeCode: objectClass), forKeyword: keyAEObjectClass)
        event.setParam(container, forKeyword: keyDirectObject)

        let reply = try appleEvents.sendForReply(event)
        guard let value = reply.paramDescriptor(forKeyword: keyDirectObject) else {
            throw MappingError.driverReply("The Wacom driver returned no element count.")
        }
        return Int(value.int32Value)
    }

    private func property(
        _ property: DescType,
        type: DescType,
        route: NSAppleEventDescriptor
    ) throws -> NSAppleEventDescriptor {
        let propertyRoute = try appleEvents.objectSpecifier(
            objectClass: DescType(formPropertyID),
            key: NSAppleEventDescriptor(typeCode: property),
            form: DescType(formPropertyID),
            container: route
        )

        let event = appleEvents.event(
            eventClass: AEEventClass(kAECoreSuite),
            eventID: AEEventID(kAEGetData)
        )
        event.setParam(propertyRoute, forKeyword: keyDirectObject)
        event.setParam(NSAppleEventDescriptor(typeCode: type), forKeyword: keyAERequestedType)

        let reply = try appleEvents.sendForReply(event)
        guard let result = reply.paramDescriptor(forKeyword: keyDirectObject) else {
            throw MappingError.driverReply(
                "The Wacom driver returned no value for property '\(fourCharString(property))'."
            )
        }
        return result
    }

    private func setProperty(
        _ property: DescType,
        type: DescType,
        value: inout UInt32,
        route: NSAppleEventDescriptor
    ) throws {
        let data = withUnsafeBytes(of: &value) { Data($0) }
        try setProperty(property, type: type, data: data, route: route)
    }

    private func setProperty(
        _ property: DescType,
        type: DescType,
        value: inout QuickDrawRectangle,
        route: NSAppleEventDescriptor
    ) throws {
        let data = withUnsafeBytes(of: &value) { Data($0) }
        try setProperty(property, type: type, data: data, route: route)
    }

    private func setProperty(
        _ property: DescType,
        type: DescType,
        data: Data,
        route: NSAppleEventDescriptor
    ) throws {
        let propertyRoute = try appleEvents.objectSpecifier(
            objectClass: DescType(formPropertyID),
            key: NSAppleEventDescriptor(typeCode: property),
            form: DescType(formPropertyID),
            container: route
        )

        let event = appleEvents.event(
            eventClass: AEEventClass(kAECoreSuite),
            eventID: AEEventID(kAESetData)
        )
        event.setParam(propertyRoute, forKeyword: keyDirectObject)
        event.setParam(NSAppleEventDescriptor(typeCode: type), forKeyword: keyAERequestedType)
        event.setParam(try appleEvents.dataDescriptor(type: type, data: data), forKeyword: keyAEData)
        try appleEvents.sendWithoutReply(event)
    }

    private func stringProperty(_ propertyCode: DescType, route: NSAppleEventDescriptor) throws -> String {
        let value = try property(propertyCode, type: typeUTF8Text, route: route)
        guard let result = value.stringValue else {
            throw MappingError.driverReply("Property '\(fourCharString(propertyCode))' was not text.")
        }
        return String(result.prefix { $0 != "\0" })
    }

    private func booleanProperty(_ propertyCode: DescType, route: NSAppleEventDescriptor) throws -> Bool {
        try property(propertyCode, type: typeBoolean, route: route).booleanValue
    }

    private func integerProperty(
        _ propertyCode: DescType,
        type: DescType,
        route: NSAppleEventDescriptor
    ) throws -> Int32 {
        try property(propertyCode, type: type, route: route).int32Value
    }

    private func enumProperty(_ propertyCode: DescType, route: NSAppleEventDescriptor) throws -> FourCharCode {
        try property(propertyCode, type: typeEnumerated, route: route).enumCodeValue
    }

    private func rectangleProperty(_ propertyCode: DescType, route: NSAppleEventDescriptor) throws -> ScreenRectangle {
        let value = try property(propertyCode, type: typeQDRectangle, route: route)
        let data = value.data
        guard data.count == MemoryLayout<QuickDrawRectangle>.size else {
            throw MappingError.driverReply(
                "Property '\(fourCharString(propertyCode))' returned \(data.count) bytes; expected \(MemoryLayout<QuickDrawRectangle>.size)."
            )
        }

        var payload = try QuickDrawRectangle(
            try ScreenRectangle(left: 0, top: 0, right: 1, bottom: 1)
        )
        _ = withUnsafeMutableBytes(of: &payload) { destination in
            data.copyBytes(to: destination)
        }
        return try payload.screenRectangle()
    }
}
