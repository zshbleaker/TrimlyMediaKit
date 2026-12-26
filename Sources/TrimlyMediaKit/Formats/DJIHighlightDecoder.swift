//
//  DJIHighlightDecoder.swift
//  TrimlyMediaKit
//
//  DJI highlight marks: the moments the user marked while recording on an
//  Osmo Action 4 / 5 Pro / 6, with the Quick Switch button or the GPS remote
//  (up to 190 per recording; the camera shows them as rhombuses on its
//  progress bar). The GoPro HiLight tag's counterpart, and treated the same.
//
//  DJI documents the feature, not the format. What is known comes from
//  ExifTool (13.x, `HighlightMarkers`, from an Action 4 sample) and was checked
//  against two Osmo Action 5 Pro recordings, with one mark and with four:
//
//  - The camera appends a top-level `free` atom **after `moov`** — a file with
//    no marks simply ends at `moov`. Its body is
//    `data` · BE UInt32 length · `hglg` · five header bytes · then one 5-byte
//    record per mark: a byte this reader ignores, and a little-endian UInt32
//    millisecond stamp. The length counts itself and everything after it, so
//    the record count is `(length - 13) / 5`.
//  - The five header bytes are `01 00 05 00 01` for one mark and
//    `01 00 05 00 04` for four: a version, then big-endian UInt16 record size
//    (5) and count. The count always agrees with the length, so the decoder
//    keeps to the length alone — one field to trust rather than two to
//    reconcile.
//
import Foundation

public nonisolated enum DJIHighlightDecoder {
    /// A body this large is reserved space, not a highlight table: 190 marks
    /// (the camera's limit) is 967 bytes.
    static let maximumTableBytes: Int64 = 4_096

    private static let signatureLength = 12
    private static let headerLength = 17
    private static let recordLength = 5

    /// The body of a top-level `free` atom → the seconds of every mark in it,
    /// in table order. `nil` when the body is not DJI's highlight table (the
    /// camera's other `free` atom is an offset table of `covr` / `snal`) or
    /// its length runs past the atom, which is a damaged table.
    public static func decode(freeAtomBody data: Data) -> [Double]? {
        let bytes = [UInt8](data)
        guard hasSignature(bytes[...]) else { return nil }
        let length = Int(MP4Bytes.u32(bytes, 4))
        guard length >= headerLength - 4, length + 4 <= bytes.count else { return nil }
        let count = (length + 4 - headerLength) / recordLength
        return (0..<count).map { index in
            let stamp = headerLength + index * recordLength + 1
            let milliseconds = UInt32(bytes[stamp])
                | UInt32(bytes[stamp + 1]) << 8
                | UInt32(bytes[stamp + 2]) << 16
                | UInt32(bytes[stamp + 3]) << 24
            return Double(milliseconds) / 1_000
        }
    }

    /// The marks in the file behind `source`, unsorted. Empty when it has no
    /// table. When it has several, the last one wins: the camera appends, so
    /// the last is the one it wrote most recently. A walk that meets a damaged
    /// atom size stops there with what it has — an atom it cannot size has no
    /// next atom.
    public static func highlights(in source: any MediaByteSource) throws -> [Double] {
        var latest: [Double] = []
        for box in try MP4Container.topLevelBoxes(source, headerOnly: true) {
            guard let size = box.size, size <= source.length - box.offset else { break }
            let length = size - Int64(box.headerLength)
            guard box.type == "free" || box.type == "skip",
                  length >= signatureLength, length <= maximumTableBytes else { continue }
            let start = box.offset + Int64(box.headerLength)
            let prefix = try source.read(at: start, count: signatureLength)
            guard hasSignature(Array(prefix)[...]) else { continue }
            if let marks = decode(freeAtomBody: try source.read(at: start, count: Int(length))) {
                latest = marks
            }
        }
        return latest
    }

    private static func hasSignature(_ bytes: ArraySlice<UInt8>) -> Bool {
        guard bytes.count >= signatureLength else { return false }
        let start = bytes.startIndex
        return bytes[start..<start + 4].elementsEqual("data".utf8)
            && bytes[start + 8..<start + 12].elementsEqual("hglg".utf8)
    }

}
