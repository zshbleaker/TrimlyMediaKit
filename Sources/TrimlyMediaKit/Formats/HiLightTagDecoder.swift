//
//  HiLightTagDecoder.swift
//  TrimlyMediaKit
//
//  GoPro HiLight tags: the moments the user marked on the camera itself, while
//  recording, by pressing the HiLight button.
//  Two places in `moov/udta` hold them, and HERO6 and later write both:
//
//  - `HMMT` (every model since HERO4): a big-endian `UInt32` count, then that
//    many `UInt32` millisecond stamps, then the zeroed rest of a fixed table
//    (100 slots, 404 bytes in every sample).
//  - `GPMF` (HERO6+): GPMF.KLV. A device whose `DVID` is `HLMT` holds a stream with
//    a `TYPE` string (`LLLllfFff` — time / in / out ms, lat, lon, alt, kind,
//    confidence, score) and one `HLMT` struct per highlight. The kind is a
//    fourCC: `MANL` is a press, anything else (`AACD` in GoPro's own HERO6
//    sample) is the camera's automatic detection and is **not** a tag — the
//    feature's whole claim is "you marked this".
//
//  Measured against GoPro's gpmf-parser samples (HERO5 / 6 / 7 / 8, MAX) and
//  `AVURLAsset`: AVFoundation hands both atoms over as raw-data metadata items
//  (`uiso/HMMT`, `uiso/GPMF` for MP4; `udta/…` for QuickTime).

import Foundation

public nonisolated enum HiLightTagDecoder {
    /// The `HMMT` atom body → seconds, in table order. Empty when the count
    /// claims more stamps than the table holds: that is a damaged atom, and
    /// reading on would turn zeroed slots into presses at 0 s.
    public static func decode(_ data: Data) -> [Double] {
        let bytes = [UInt8](data)
        guard let count = readUInt32(bytes, at: 0) else { return [] }
        let available = (bytes.count - 4) / 4
        guard count <= available else { return [] }
        return (0..<Int(count)).compactMap { slot in
            readUInt32(bytes, at: 4 + slot * 4).map { Double($0) / 1_000 }
        }
    }

    /// The `GPMF` atom body → the seconds of every manual (`MANL`) highlight.
    public static func decodeGPMF(_ data: Data) -> [Double] {
        var stamps: [Double] = []
        collectHighlights(in: [UInt8](data), range: 0..<data.count, depth: 0, into: &stamps)
        return stamps
    }

    /// How many nested levels the walk enters. GoPro's highlights sit two
    /// below the atom (`DEVC` › `STRM` › `HLMT`); a nesting costs a file only 8
    /// bytes, so without a bound a crafted atom recursed until the stack ran out
    /// — on every file opened. (2026-10-07 audit N-L2)
    static let maximumNestingDepth = 8

    /// Recurses through nested entries (type 0) and decodes every level that
    /// holds `HLMT` structs beside the `TYPE` that describes them.
    private static func collectHighlights(
        in bytes: [UInt8],
        range: Range<Int>,
        depth: Int,
        into stamps: inout [Double]
    ) {
        guard depth <= maximumNestingDepth else { return }
        let level = GPMF.entries(in: bytes, range: range)
        if let structs = level.first(where: { $0.key == "HLMT" && $0.type == UInt8(ascii: "?") }),
           let typeEntry = level.first(where: { $0.key == "TYPE" }) {
            let typeString = String(decoding: bytes[typeEntry.payload], as: UTF8.self)
            let scale = level.first(where: { $0.key == "SCAL" }).flatMap { timeScale(of: $0, in: bytes) } ?? 1
            stamps += manualStamps(structs, typeString: typeString, scale: scale, in: bytes)
        }
        for entry in level where entry.type == 0 {
            collectHighlights(in: bytes, range: entry.payload, depth: depth + 1, into: &stamps)
        }
    }

    private static func manualStamps(
        _ structs: GPMF.KLV,
        typeString: String,
        scale: Double,
        in bytes: [UInt8]
    ) -> [Double] {
        guard let fields = fieldLayout(typeString),
              let time = fields.first,
              time.size == 4,
              "LlSs".contains(time.type),
              let kind = fields.first(where: { $0.type == "F" }),
              fields.last.map({ $0.offset + $0.size }) == structs.structSize,
              scale > 0 else {
            return []
        }
        return (0..<structs.repeatCount).compactMap { index in
            let base = structs.payload.lowerBound + index * structs.structSize
            let kindBytes = bytes[base + kind.offset..<base + kind.offset + 4]
            guard Array(kindBytes) == Array("MANL".utf8),
                  let raw = readUInt32(bytes, at: base + time.offset) else { return nil }
            let milliseconds = time.type == "l" ? Double(Int32(bitPattern: raw)) : Double(raw)
            return milliseconds / scale / 1_000
        }
    }

    /// `SCAL` is one divisor for every field, or one per field; the time is the
    /// first field either way.
    private static func timeScale(of entry: GPMF.KLV, in bytes: [UInt8]) -> Double? {
        guard entry.structSize == 4, let raw = readUInt32(bytes, at: entry.payload.lowerBound) else { return nil }
        switch entry.type {
        case UInt8(ascii: "l"): return Double(Int32(bitPattern: raw))
        case UInt8(ascii: "L"): return Double(raw)
        case UInt8(ascii: "f"): return Double(Float(bitPattern: raw))
        default: return nil
        }
    }

    private struct Field {
        var type: Character
        var offset: Int
        var size: Int
    }

    /// A GPMF `TYPE` string (`LLLllfFff`, with optional `x[n]` arrays) → byte
    /// layout. Nil for any type this reader does not know the width of.
    private static func fieldLayout(_ typeString: String) -> [Field]? {
        let widths: [Character: Int] = [
            "b": 1, "B": 1, "c": 1, "s": 2, "S": 2,
            "l": 4, "L": 4, "f": 4, "F": 4, "q": 4,
            "d": 8, "j": 8, "J": 8, "Q": 8, "G": 16, "U": 16,
        ]
        var fields: [Field] = []
        var offset = 0
        var characters = Array(typeString.trimmingCharacters(in: CharacterSet(charactersIn: "\0")))[...]
        while let type = characters.popFirst() {
            guard let width = widths[type] else { return nil }
            var count = 1
            if characters.first == "[" {
                guard let close = characters.firstIndex(of: "]"),
                      let parsed = Int(String(characters[characters.startIndex + 1..<close])),
                      parsed > 0 else { return nil }
                count = parsed
                characters = characters[(close + 1)...]
            }
            fields.append(Field(type: type, offset: offset, size: width * count))
            offset += width * count
        }
        return fields.isEmpty ? nil : fields
    }

    private static func readUInt32(_ bytes: [UInt8], at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= bytes.count else { return nil }
        return UInt32(bytes[offset]) << 24
            | UInt32(bytes[offset + 1]) << 16
            | UInt32(bytes[offset + 2]) << 8
            | UInt32(bytes[offset + 3])
    }
}
