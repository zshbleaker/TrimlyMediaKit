import Foundation

@_spi(Trimly360Kit) public enum GPMF {
    public struct KLV {
        public let key: String
        public let type: UInt8
        public let structSize: Int
        public let repeatCount: Int
        public let payload: Range<Int>
    }

    /// The KLV entries directly inside `range`. Stops at the zero padding that
    /// fills the rest of the atom, or at anything that would run past `range`.
    public static func entries(in bytes: [UInt8], range: Range<Int>) -> [KLV] {
        guard range.lowerBound >= 0, range.upperBound <= bytes.count else { return [] }
        var result: [KLV] = []
        var offset = range.lowerBound
        while offset + 8 <= range.upperBound {
            let keyBytes = bytes[offset..<offset + 4]
            guard keyBytes.contains(where: { $0 != 0 }),
                  let key = String(bytes: keyBytes, encoding: .ascii) else { break }
            let structSize = Int(bytes[offset + 5])
            let repeatCount = Int(bytes[offset + 6]) << 8 | Int(bytes[offset + 7])
            let length = structSize * repeatCount
            let start = offset + 8
            guard start + length <= range.upperBound else { break }
            result.append(KLV(
                key: key,
                type: bytes[offset + 4],
                structSize: structSize,
                repeatCount: repeatCount,
                payload: start..<start + length
            ))
            offset = start + ((length + 3) & ~3)
        }
        return result
    }
}
