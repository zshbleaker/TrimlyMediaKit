//
//  HiLightTagDecoderTests.swift
//  TrimlyTests
//
//  GoPro HiLight tags, as the camera writes them into `moov/udta`: the legacy
//  `HMMT` table every model since HERO4 carries, and the `HLMT` structs in the
//  `GPMF` atom of HERO6 and later. The GPMF fixture is the real "Highlights"
//  device from GoPro's own `hero6.mp4` sample (gpmf-parser/samples), whose one
//  entry is an *automatic* tag — the case that must not become a marker.
//

import Foundation
import Testing
import TrimlyMediaKit

@Suite("GoPro HiLight tag decoder")
struct HiLightTagDecoderTests {

    // MARK: - HMMT

    /// `count`, then `count` big-endian millisecond stamps, then the zeroed
    /// remainder of the camera's fixed 100-slot table.
    private static func hmmt(count: UInt32, stamps: [UInt32], slots: Int = 100) -> Data {
        var bytes = bigEndian(count)
        for slot in 0..<slots {
            bytes += bigEndian(slot < stamps.count ? stamps[slot] : 0)
        }
        return Data(bytes)
    }

    private static func bigEndian(_ value: UInt32) -> [UInt8] {
        withUnsafeBytes(of: value.bigEndian, Array.init)
    }

    @Test func emptyDataHasNoTags() {
        #expect(HiLightTagDecoder.decode(Data()).isEmpty)
    }

    @Test func dataShorterThanTheCountHasNoTags() {
        #expect(HiLightTagDecoder.decode(Data([0, 0, 1])).isEmpty)
    }

    /// What every GoPro sample without a button press carries: a zero count and
    /// 100 zeroed slots (404 bytes).
    @Test func zeroCountTableHasNoTags() {
        let data = Self.hmmt(count: 0, stamps: [])
        #expect(data.count == 404)
        #expect(HiLightTagDecoder.decode(data).isEmpty)
    }

    @Test func readsCountedStampsAsSeconds() {
        let data = Self.hmmt(count: 2, stamps: [1_500, 12_250])
        #expect(HiLightTagDecoder.decode(data) == [1.5, 12.25])
    }

    /// Big-endian: read little-endian, 0x000005DC (1 500 ms) would be ~3.7
    /// million seconds.
    @Test func stampsAreBigEndian() {
        let data = Data([0, 0, 0, 1, 0x00, 0x00, 0x05, 0xDC])
        #expect(HiLightTagDecoder.decode(data) == [1.5])
    }

    /// Slots past `count` are the zero-filled remainder, not presses at 0 s.
    @Test func ignoresSlotsPastTheCount() {
        let data = Self.hmmt(count: 1, stamps: [4_000, 9_000])
        #expect(HiLightTagDecoder.decode(data) == [4])
    }

    /// A count the table cannot hold is a damaged atom, and reading it anyway
    /// would turn zeroed slots into presses at 0 s.
    @Test func countLongerThanTheTableIsRejected() {
        let data = Self.hmmt(count: 5, stamps: [1_000, 2_000], slots: 2)
        #expect(HiLightTagDecoder.decode(data).isEmpty)
        #expect(HiLightTagDecoder.decode(Self.hmmt(count: .max, stamps: [])).isEmpty)
    }

    @Test func aTrailingPartialSlotDoesNotCount() {
        var bytes = [UInt8](Self.hmmt(count: 1, stamps: [2_000], slots: 1))
        bytes += [0xFF, 0xFF]
        #expect(HiLightTagDecoder.decode(Data(bytes)) == [2])
    }

    // MARK: - GPMF

    /// The HERO6 sample's "Highlights" device, verbatim: TSMP, RMRK, TYPE
    /// `LLLllfFff`, SCAL, and one 36-byte HLMT struct — time 11 113 ms, in
    /// 10 846 ms, out 11 113 ms, no location, type `AACD`, confidence and score.
    private static let hero6HighlightsDevice = hex(
        "44455643000101044456494446040001484c4d5444564e4d6301000a486967686c696768747300005354524d000100dc"
        + "54534d504c04000100000001524d524b635a00017374727563743a2054696d6520286d73292c20696e20286d73292c"
        + "206f757420286d73292c204c6f636174696f6e2058595a20286465672c6465672c6d292c20547970652c20436f6e66"
        + "6964656e6365202825292053636f7265000054595045630900014c4c4c6c6c664666660000005343414c6c04000900"
        + "0000010000000100000001009896800098968000000001000000010000000100000001484c4d543f24000100002b69"
        + "00002a5e00002b6900000000000000000000000041414344404384a0406c19c5"
    )

    /// The real atom's global-settings device ahead of the highlights, then
    /// zero padding — the shape `udta/GPMF` actually has.
    private static func gpmfAtom(_ highlights: [UInt8]) -> Data {
        let settings = klv("DEVC", type: 0, size: 1, payload: klv("DVID", type: "L", size: 4, payload: bigEndian(1)))
        return Data(settings + highlights + [UInt8](repeating: 0, count: 64))
    }

    private static func klv(_ key: String, type: Character, size: UInt8, payload: [UInt8]) -> [UInt8] {
        klv(key, type: type.asciiValue!, size: size, payload: payload)
    }

    private static func klv(_ key: String, type: UInt8, size: UInt8, payload: [UInt8]) -> [UInt8] {
        let repeatCount = UInt16(payload.count / Int(size))
        var bytes = Array(key.utf8) + [type, size]
        bytes += withUnsafeBytes(of: repeatCount.bigEndian, Array.init)
        bytes += payload
        while bytes.count % 4 != 0 { bytes.append(0) }
        return bytes
    }

    /// One `LLLllfFff` HLMT struct.
    private static func highlight(ms: UInt32, kind: String) -> [UInt8] {
        bigEndian(ms) + bigEndian(ms) + bigEndian(ms)
            + [UInt8](repeating: 0, count: 12)
            + Array(kind.utf8)
            + [UInt8](repeating: 0, count: 8)
    }

    private static func highlightsDevice(
        _ entries: [[UInt8]],
        type: String = "LLLllfFff",
        structSize: UInt8 = 36
    ) -> [UInt8] {
        let stream = klv("TYPE", type: "c", size: UInt8(type.utf8.count), payload: Array(type.utf8))
            + klv("HLMT", type: "?", size: structSize, payload: entries.flatMap { $0 })
        return klv(
            "DEVC",
            type: 0,
            size: 1,
            payload: klv("DVID", type: "F", size: 4, payload: Array("HLMT".utf8))
                + klv("STRM", type: 0, size: 1, payload: stream)
        )
    }

    private static func hex(_ string: String) -> [UInt8] {
        var bytes: [UInt8] = []
        var index = string.startIndex
        while index < string.endIndex {
            let next = string.index(index, offsetBy: 2)
            bytes.append(UInt8(string[index..<next], radix: 16)!)
            index = next
        }
        return bytes
    }

    /// `depth` levels of nested (type 0) entries around `innermost`, each one
    /// 8 bytes of header — the cheapest nesting a file can carry.
    private static func nested(depth: Int, around innermost: [UInt8]) -> [UInt8] {
        var payload = innermost
        while payload.count % 4 != 0 { payload.append(0) }
        // Headers outermost first; level `i` wraps everything after it.
        var bytes: [UInt8] = []
        bytes.reserveCapacity(depth * 8 + payload.count)
        for level in 0..<depth {
            let inside = (depth - level - 1) * 8 + payload.count
            bytes += Array("DEVC".utf8) + [0, 4]
            bytes += withUnsafeBytes(of: UInt16(inside / 4).bigEndian, Array.init)
        }
        return bytes + payload
    }

    /// `refreshMediaKind` runs this on every file opened. A crafted `udta/GPMF`
    /// nesting tens of thousands of levels deep, 8 bytes each, recursed until
    /// the stack ran out. Real GPMF nests a few levels. (2026-10-07 audit N-L2)
    @Test func aDeeplyNestedAtomIsNotWalkedToTheBottom() {
        let device = Self.highlightsDevice([Self.highlight(ms: 3_000, kind: "MANL")])
        let atom = Self.gpmfAtom(Self.nested(depth: 30_000, around: device))
        #expect(HiLightTagDecoder.decodeGPMF(atom).isEmpty)
    }

    @Test func aHighlightAFewLevelsFurtherDownIsStillRead() {
        let device = Self.highlightsDevice([Self.highlight(ms: 3_000, kind: "MANL")])
        #expect(HiLightTagDecoder.decodeGPMF(Self.gpmfAtom(Self.nested(depth: 3, around: device))) == [3])
    }

    /// The camera's own detection, not a press: "the user marked this" is the
    /// whole promise of the feature.
    @Test func automaticHighlightsAreNotTags() {
        #expect(Self.hero6HighlightsDevice.count == 268)
        #expect(HiLightTagDecoder.decodeGPMF(Self.gpmfAtom(Self.hero6HighlightsDevice)).isEmpty)
    }

    /// The same real struct with its type set to `MANL`.
    @Test func manualHighlightIsReadFromTheRealLayout() {
        var device = Self.hero6HighlightsDevice
        let kind = device.count - 12
        #expect(Array(device[kind..<kind + 4]) == Array("AACD".utf8))
        device.replaceSubrange(kind..<kind + 4, with: Array("MANL".utf8))
        #expect(HiLightTagDecoder.decodeGPMF(Self.gpmfAtom(device)) == [11.113])
    }

    @Test func readsEveryManualEntryAndSkipsTheRest() {
        let device = Self.highlightsDevice([
            Self.highlight(ms: 3_000, kind: "MANL"),
            Self.highlight(ms: 7_500, kind: "AACD"),
            Self.highlight(ms: 20_000, kind: "MANL"),
        ])
        #expect(HiLightTagDecoder.decodeGPMF(Self.gpmfAtom(device)) == [3, 20])
    }

    /// HERO7 / HERO8 / MAX samples: the device is announced but holds no stream.
    @Test func announcedDeviceWithoutEntriesHasNoTags() {
        let device = Self.klv(
            "DEVC",
            type: 0,
            size: 1,
            payload: Self.klv("DVID", type: "F", size: 4, payload: Array("HLMT".utf8))
        )
        #expect(HiLightTagDecoder.decodeGPMF(Self.gpmfAtom(device)).isEmpty)
    }

    /// The TYPE string says 36 bytes; a struct of any other size is a layout
    /// this decoder does not know, and guessing offsets would read garbage.
    @Test func structSizeThatDisagreesWithTypeIsRejected() {
        let entry = Self.highlight(ms: 3_000, kind: "MANL") + [0, 0, 0, 0]
        let device = Self.highlightsDevice([entry], structSize: 40)
        #expect(HiLightTagDecoder.decodeGPMF(Self.gpmfAtom(device)).isEmpty)
    }

    @Test func typeWithoutAKindFieldIsRejected() {
        let entry = bigEndian3(3_000)
        let device = Self.highlightsDevice([entry], type: "LLL", structSize: 12)
        #expect(HiLightTagDecoder.decodeGPMF(Self.gpmfAtom(device)).isEmpty)
    }

    private func bigEndian3(_ ms: UInt32) -> [UInt8] {
        Self.bigEndian(ms) + Self.bigEndian(ms) + Self.bigEndian(ms)
    }

    @Test func truncatedOrGarbageGPMFHasNoTags() {
        #expect(HiLightTagDecoder.decodeGPMF(Data()).isEmpty)
        #expect(HiLightTagDecoder.decodeGPMF(Data(Self.hero6HighlightsDevice.prefix(100))).isEmpty)
        #expect(HiLightTagDecoder.decodeGPMF(Data([UInt8](repeating: 0xFF, count: 64))).isEmpty)
    }
}
