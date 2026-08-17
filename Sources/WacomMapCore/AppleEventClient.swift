import AppKit
import Carbon.HIToolbox
import Foundation

final class AppleEventClient {
    private let target: NSAppleEventDescriptor
    private let timeoutTicks: Int

    init(
        applicationSignature: FourCharCode,
        bundleIdentifier: String? = nil,
        timeoutSeconds: Int32 = 5
    ) throws {
        let target: NSAppleEventDescriptor
        if let bundleIdentifier {
            target = NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier)
        } else {
            var signature = applicationSignature
            guard let signatureTarget = NSAppleEventDescriptor(
                descriptorType: typeApplSignature,
                bytes: &signature,
                length: MemoryLayout.size(ofValue: signature)
            ) else {
                throw MappingError.appleEvent("Could not create the Wacom driver Apple Event target.")
            }
            target = signatureTarget
        }

        self.target = target
        self.timeoutTicks = Int(timeoutSeconds) * 60
    }

    func event(eventClass: AEEventClass, eventID: AEEventID) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(
            eventClass: eventClass,
            eventID: eventID,
            targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
    }

    func requestAutomationPermission(
        eventClass: AEEventClass = AEEventClass(kAECoreSuite),
        eventID: AEEventID = AEEventID(kAEGetData)
    ) throws {
        guard let address = target.aeDesc else {
            throw MappingError.appleEvent("Could not inspect the Wacom driver Apple Event target.")
        }
        let status = AEDeterminePermissionToAutomateTarget(address, eventClass, eventID, true)
        guard status == noErr else {
            throw appleEventError(status, operation: "Automation permission check")
        }
    }

    func sendForReply(_ event: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        var reply = AppleEvent()
        let status = AESendMessage(event.aeDesc, &reply, AESendMode(kAEWaitReply), timeoutTicks)
        guard status == noErr else {
            throw appleEventError(status, operation: eventDescription(event))
        }

        let descriptor = NSAppleEventDescriptor(aeDescNoCopy: &reply)
        try throwIfReplyContainsError(descriptor)
        return descriptor
    }

    func sendWithoutReply(_ event: NSAppleEventDescriptor) throws {
        let status = AESendMessage(event.aeDesc, nil, AESendMode(kAENoReply), timeoutTicks)
        guard status == noErr else {
            throw appleEventError(status, operation: eventDescription(event))
        }
    }

    func objectSpecifier(
        objectClass: DescType,
        key: NSAppleEventDescriptor,
        form: DescType,
        container: NSAppleEventDescriptor? = nil
    ) throws -> NSAppleEventDescriptor {
        var result = AEDesc()
        var keyDescriptor = key.aeDesc!.pointee
        var containerDescriptor = (container ?? NSAppleEventDescriptor.null()).aeDesc!.pointee

        let status = CreateObjSpecifier(
            objectClass,
            &containerDescriptor,
            form,
            &keyDescriptor,
            false,
            &result
        )
        guard status == noErr else {
            throw MappingError.appleEvent("Could not build Wacom Apple Event route (OSStatus \(status)).")
        }

        return NSAppleEventDescriptor(aeDescNoCopy: &result)
    }

    func uint32Descriptor(_ value: UInt32) throws -> NSAppleEventDescriptor {
        var mutableValue = value
        guard let descriptor = NSAppleEventDescriptor(
            descriptorType: typeUInt32,
            bytes: &mutableValue,
            length: MemoryLayout<UInt32>.size
        ) else {
            throw MappingError.appleEvent("Could not encode UInt32 Apple Event data.")
        }
        return descriptor
    }

    func dataDescriptor(type: DescType, data: Data) throws -> NSAppleEventDescriptor {
        let descriptor = data.withUnsafeBytes { bytes in
            NSAppleEventDescriptor(
                descriptorType: type,
                bytes: bytes.baseAddress,
                length: bytes.count
            )
        }
        guard let descriptor else {
            throw MappingError.appleEvent("Could not encode Apple Event data of type '\(fourCharString(type))'.")
        }
        return descriptor
    }

    private func throwIfReplyContainsError(_ reply: NSAppleEventDescriptor) throws {
        guard let errorNumber = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber)) else {
            return
        }

        let code = errorNumber.int32Value
        guard code != 0 else { return }
        let message = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorString))?.stringValue
            ?? "The Wacom driver returned an Apple Event error."
        throw MappingError.driverReply("\(message) (\(code))")
    }

    private func appleEventError(_ status: OSStatus, operation: String) -> MappingError {
        let hint: String
        switch status {
        case OSStatus(errAEEventNotPermitted):
            hint = " macOS denied Automation access. Allow the calling app under System Settings > Privacy & Security > Automation."
        case OSStatus(errAETimeout):
            hint = " The installed Wacom driver did not answer within the timeout."
        case OSStatus(procNotFound):
            hint = " Make sure the Wacom driver is installed and running."
        default:
            hint = ""
        }
        return .appleEvent("Apple Event failed during \(operation) (OSStatus \(status)).\(hint)")
    }

    private func eventDescription(_ event: NSAppleEventDescriptor) -> String {
        let eventClass = event.attributeDescriptor(forKeyword: keyEventClassAttr)?.typeCodeValue ?? 0
        let eventID = event.attributeDescriptor(forKeyword: keyEventIDAttr)?.typeCodeValue ?? 0
        return "'\(fourCharString(eventClass))/\(fourCharString(eventID))'"
    }
}
