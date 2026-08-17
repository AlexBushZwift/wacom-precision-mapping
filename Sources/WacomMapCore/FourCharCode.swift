import Foundation

typealias FourCharCode = UInt32

func fourCharCode(_ value: StaticString) -> FourCharCode {
    let bytes = value.withUTF8Buffer { Array($0) }
    precondition(bytes.count == 4, "A four-character code must contain exactly four UTF-8 bytes")

    return bytes.reduce(0) { result, byte in
        (result << 8) | FourCharCode(byte)
    }
}

func fourCharString(_ value: FourCharCode) -> String {
    let bytes: [UInt8] = [
        UInt8((value >> 24) & 0xff),
        UInt8((value >> 16) & 0xff),
        UInt8((value >> 8) & 0xff),
        UInt8(value & 0xff)
    ]
    return String(bytes: bytes, encoding: .macOSRoman) ?? String(format: "0x%08x", value)
}
