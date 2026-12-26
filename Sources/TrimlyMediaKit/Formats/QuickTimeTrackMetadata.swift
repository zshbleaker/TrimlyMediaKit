import AVFoundation
import Foundation

/// QuickTime keyed metadata on the first video track.
public nonisolated enum QuickTimeTrackMetadata {
    /// One item, as `ilst` stores it: the QuickTime well-known type of the
    /// value, the value's locale and its big-endian bytes. An iPhone marks its
    /// lens strings `en-US`.
    public struct Item: Equatable, Sendable {
        public let key: String
        public let type: UInt32
        public var locale: UInt32
        public let value: Data

        public init(key: String, type: UInt32, locale: UInt32 = 0, value: Data) {
            self.key = key
            self.type = type
            self.locale = locale
            self.value = value
        }
    }

    /// A BCP 47 tag as `data`'s locale field: the two ASCII letters of the
    /// country, then the packed ISO 639-2 language. Zero, "any", for a part
    /// the tag does not name.
    public static func localeCode(forTag tag: String?) -> UInt32 {
        guard let tag else { return 0 }
        let locale = Locale(identifier: tag)
        let letters = Array((locale.region?.identifier ?? "").utf8)
        let country = letters.count == 2 ? UInt32(letters[0]) << 8 | UInt32(letters[1]) : 0
        let code = Array((locale.language.languageCode?.identifier(.alpha3) ?? "").utf8)
        let language: UInt32 = code.count == 3 && code.allSatisfy { (0x61...0x7A).contains($0) }
            ? code.reduce(0) { $0 << 5 | UInt32($1 - 0x60) }
            : 0
        return country << 16 | language
    }

    /// `value` in the type the source declared; nil for one `ilst` has no
    /// well-known number type for here.
    public static func item(key: String, value: Any, dataType: String?) -> Item? {
        if let string = value as? String {
            return Item(key: key, type: 1, value: Data(string.utf8))
        }
        guard let number = value as? NSNumber, let dataType else { return nil }
        func bigEndian<T: FixedWidthInteger>(_ value: T) -> Data {
            withUnsafeBytes(of: value.bigEndian) { Data($0) }
        }
        let (type, data): (UInt32, Data)
        switch dataType as CFString {
        case kCMMetadataBaseDataType_SInt8: (type, data) = (21, bigEndian(number.int8Value))
        case kCMMetadataBaseDataType_SInt16: (type, data) = (21, bigEndian(number.int16Value))
        case kCMMetadataBaseDataType_SInt32: (type, data) = (21, bigEndian(number.int32Value))
        case kCMMetadataBaseDataType_SInt64: (type, data) = (21, bigEndian(number.int64Value))
        case kCMMetadataBaseDataType_UInt8: (type, data) = (22, bigEndian(number.uint8Value))
        case kCMMetadataBaseDataType_UInt16: (type, data) = (22, bigEndian(number.uint16Value))
        case kCMMetadataBaseDataType_UInt32: (type, data) = (22, bigEndian(number.uint32Value))
        case kCMMetadataBaseDataType_UInt64: (type, data) = (22, bigEndian(number.uint64Value))
        case kCMMetadataBaseDataType_Float32: (type, data) = (23, bigEndian(number.floatValue.bitPattern))
        case kCMMetadataBaseDataType_Float64: (type, data) = (24, bigEndian(number.doubleValue.bitPattern))
        default: return nil
        }
        return Item(key: key, type: type, value: data)
    }

    // MARK: - The moov box

    public enum WriteError: Error, Equatable {
        case malformed
        case noVideoTrack
    }

    /// `moov` (header included) with `items` as the first video track's
    /// metadata, or nil when that track already has some. The box goes last in
    /// the track, so only the track's and the movie's sizes change.
    public static func appending(_ items: [Item], toMoovBox moov: Data) throws -> Data? {
        guard !items.isEmpty else { return nil }
        var bytes = [UInt8](moov)
        guard let movie = boxes(bytes, in: 0..<bytes.count).first,
              movie.type == "moov", movie.range.upperBound == bytes.count else { throw WriteError.malformed }
        let video = boxes(bytes, in: movie.payload).first { track in
            track.type == "trak" && boxes(bytes, in: track.payload).contains { media in
                media.type == "mdia" && boxes(bytes, in: media.payload).contains {
                    $0.type == "hdlr" && isVideoHandler(bytes, $0)
                }
            }
        }
        guard let video else { throw WriteError.noVideoTrack }
        guard !boxes(bytes, in: video.payload).contains(where: { $0.type == "meta" }) else { return nil }

        // A zero-sized child would swallow metadata appended after it.
        let children = boxes(bytes, in: video.payload)
        guard let last = children.last, last.end == video.end,
              MP4Bytes.u32(bytes, last.start) != 0 else { throw WriteError.malformed }
        let meta = try metaBox(items)
        try grow(movie, by: meta.count, in: &bytes)
        try grow(video, by: meta.count, in: &bytes)
        bytes.insert(contentsOf: meta, at: video.range.upperBound)
        return Data(bytes)
    }

    /// QuickTime's `meta`: an `mdta` handler, the key names, then one value
    /// per key, addressed by its 1-based index. The bytes AVAssetWriter writes
    /// for `AVAssetWriterInput.metadata` (`CameraTrackMetadataTests`).
    public static func metaBox(_ items: [Item]) throws -> [UInt8] {
        var writer = QuickTimeBoxWriter()
        try writer.box("meta") { meta in
            try meta.fullBox("hdlr") {
                $0.u32(0)
                $0.fourCC("mdta")
                $0.zeros(14)
            }
            try meta.fullBox("keys") { keys in
                keys.u32(UInt32(items.count))
                for item in items {
                    try keys.box("mdta") { $0.append(Data(item.key.utf8)) }
                }
            }
            try meta.box("ilst") { list in
                for (index, item) in items.enumerated() {
                    // An `ilst` entry's type field is the key's index.
                    guard let size = UInt32(exactly: 24 + item.value.count) else { throw WriteError.malformed }
                    list.u32(size)
                    list.u32(UInt32(index + 1))
                    try list.box("data") {
                        $0.u32(item.type)
                        $0.u32(item.locale)
                        $0.append(item.value)
                    }
                }
            }
        }
        return writer.bytes
    }

    private typealias Box = MP4Bytes.Box

    private static func boxes(_ bytes: [UInt8], in range: Range<Int>) -> [Box] {
        MP4Bytes.boxes(bytes, start: range.lowerBound, end: range.upperBound)
    }

    /// Version and flags, the component type, then the handler: `vide`.
    private static func isVideoHandler(_ bytes: [UInt8], _ handler: Box) -> Bool {
        let start = handler.payload.lowerBound + 8
        return start + 4 <= handler.payload.upperBound && bytes[start..<(start + 4)].elementsEqual("vide".utf8)
    }

    /// Adds `count` to a box's size field, at the width it has.
    private static func grow(_ box: Box, by count: Int, in bytes: inout [UInt8]) throws {
        let isWide = box.payload.lowerBound - box.range.lowerBound == 16
        let size = UInt64(box.range.count + count)
        guard isWide || size <= UInt64(UInt32.max) else { throw WriteError.malformed }
        let (offset, width) = isWide ? (box.range.lowerBound + 8, 8) : (box.range.lowerBound, 4)
        for index in 0..<width {
            bytes[offset + index] = UInt8(truncatingIfNeeded: size >> UInt64(8 * (width - 1 - index)))
        }
    }
}

private extension MP4Bytes.Box {
    var range: Range<Int> { start..<end }
    var payload: Range<Int> { payloadStart..<end }
}
