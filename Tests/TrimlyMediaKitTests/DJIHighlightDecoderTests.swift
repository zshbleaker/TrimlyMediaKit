//
//  DJIHighlightDecoderTests.swift
//  TrimlyTests
//
//  DJI highlight marks (Osmo Action 4 / 5 Pro / 6): the moments the user
//  marked with the Quick Switch button while recording. The camera appends
//  them as a top-level `free` atom after `moov` — invisible to AVFoundation —
//  so the decoder walks the file's top-level atoms itself, through a reader.
//
//  Both fixtures are real atom bodies from Osmo Action 5 Pro recordings, as
//  ExifTool 13.44 reads them: one mark in a 10.13 s clip (`HighlightMarkers:
//  5`), and four in a 21.44 s one (`4, 10, 16, 20`).
//

import TrimlyMediaKitTestSupport
import TrimlyMediaKit
import Foundation
import Synchronization
import Testing

@Suite("DJI highlight decoder")
struct DJIHighlightDecoderTests {

    /// `data` · length 18 · `hglg` · 01 00 05 00 01 · 00 + LE 5000 ms.
    static let osmoAction5ProBody: [UInt8] = [
        0x64, 0x61, 0x74, 0x61, 0x00, 0x00, 0x00, 0x12, 0x68, 0x67, 0x6C, 0x67,
        0x01, 0x00, 0x05, 0x00, 0x01, 0x00, 0x88, 0x13, 0x00, 0x00,
    ]

    /// `data` · length 33 · `hglg` · 01 00 05 00 04 · four records.
    static let osmoAction5ProFourMarksBody: [UInt8] = [
        0x64, 0x61, 0x74, 0x61, 0x00, 0x00, 0x00, 0x21, 0x68, 0x67, 0x6C, 0x67,
        0x01, 0x00, 0x05, 0x00, 0x04,
        0x00, 0xA0, 0x0F, 0x00, 0x00,
        0x00, 0x10, 0x27, 0x00, 0x00,
        0x00, 0x80, 0x3E, 0x00, 0x00,
        0x00, 0x20, 0x4E, 0x00, 0x00,
    ]

    /// The same layout with `milliseconds.count` records.
    static func body(_ milliseconds: [UInt32]) -> [UInt8] {
        var records: [UInt8] = []
        for value in milliseconds {
            records.append(0)
            records += withUnsafeBytes(of: value.littleEndian, Array.init)
        }
        let length = UInt32(13 + records.count)
        return Array("data".utf8) + bigEndian(length) + Array("hglg".utf8)
            + [0x01, 0x00, 0x05] + withUnsafeBytes(of: UInt16(milliseconds.count).bigEndian, Array.init)
            + records
    }

    static func bigEndian(_ value: UInt32) -> [UInt8] {
        withUnsafeBytes(of: value.bigEndian, Array.init)
    }

    // MARK: - Atom body

    @Test func realOsmoAction5ProBodyIsOneMarkAtFiveSeconds() {
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(Self.osmoAction5ProBody)) == [5])
    }

    @Test func realFourMarkBodyIsEveryPressInOrder() {
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(Self.osmoAction5ProFourMarksBody)) == [4, 10, 16, 20])
    }

    /// The fixture builder must write what the camera writes, or every
    /// synthetic test below proves nothing.
    @Test func builderMatchesTheCamerasBytes() {
        #expect(Self.body([5_000]) == Self.osmoAction5ProBody)
        #expect(Self.body([4_000, 10_000, 16_000, 20_000]) == Self.osmoAction5ProFourMarksBody)
    }

    @Test func everyRecordIsAMark() {
        let body = Self.body([1_000, 62_500, 3_000])
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(body)) == [1, 62.5, 3])
    }

    @Test func aTableWithNoRecordsIsEmptyNotForeign() {
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(Self.body([]))) == [])
    }

    /// The other `free` atom every DJI recording carries: an offset table of
    /// `covr` / `snal`. Not a highlight table.
    @Test func theAtomOffsetTableIsNotHighlights() {
        let table: [UInt8] = Array("covr".utf8) + [0, 0, 0, 0, 0x08, 0x48, 0xB6, 0x10, 0, 1, 0x5C, 0xC5]
            + Array("snal".utf8) + [0, 0, 0, 0, 0x08, 0x4A, 0x12, 0xED, 0, 1, 0x5C, 0xC5]
            + [UInt8](repeating: 0, count: 64)
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(table)) == nil)
    }

    @Test func paddingIsNotHighlights() {
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data()) == nil)
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(count: 64)) == nil)
    }

    /// A length that runs past the atom is a damaged table: nothing in it can
    /// be trusted, so no marks rather than garbage ones.
    @Test func aLengthPastTheAtomIsRejected() {
        var body = Self.body([1_000, 2_000])
        body.removeLast(3)
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(body)) == nil)
    }

    @Test func aLengthShorterThanTheHeaderIsRejected() {
        var body = Self.osmoAction5ProBody
        body.replaceSubrange(4..<8, with: Self.bigEndian(12))
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(body)) == nil)
    }

    /// Bytes after the length (the atom is padded) are not records.
    @Test func bytesPastTheLengthAreIgnored() {
        let body = Self.osmoAction5ProBody + [0, 0x10, 0x27, 0, 0, 0, 0]
        #expect(DJIHighlightDecoder.decode(freeAtomBody: Data(body)) == [5])
    }

    // MARK: - Top-level walk

    /// Shaped like the camera's file: `ftyp`, the offset table, `mdat`,
    /// `moov`, then the appended highlight atom.
    static func djiFile(highlights: [UInt8]?, mdatBytes: Int = 4_096) -> [UInt8] {
        let table: [UInt8] = Array("covr".utf8) + [UInt8](repeating: 0, count: 60)
        var file = MP4Fixture.box("ftyp", Array("isom".utf8) + [0, 0, 2, 0] + Array("isomiso2mp41".utf8))
        file += MP4Fixture.box("free", [])
        file += MP4Fixture.box("free", table)
        file += MP4Fixture.box("mdat", [UInt8](repeating: 0xAB, count: mdatBytes))
        file += MP4Fixture.box("moov", MP4Fixture.box("mvhd", [UInt8](repeating: 0, count: 100)))
        if let highlights { file += MP4Fixture.box("free", highlights) }
        return file
    }

    @Test func walkFindsTheAppendedAtom() throws {
        let reader = SpyReader(Self.djiFile(highlights: Self.osmoAction5ProBody))
        #expect(try DJIHighlightDecoder.highlights(in: reader) == [5])
    }

    @Test func fileWithoutTheAtomHasNoHighlights() throws {
        let reader = SpyReader(Self.djiFile(highlights: nil))
        #expect(try DJIHighlightDecoder.highlights(in: reader).isEmpty)
    }

    /// The point of walking rather than scanning: `mdat` is skipped by its
    /// header, so a multi-gigabyte recording costs a few dozen bytes.
    @Test func walkNeverReadsMediaData() throws {
        let reader = SpyReader(Self.djiFile(highlights: Self.osmoAction5ProBody, mdatBytes: 4_000_000))
        _ = try DJIHighlightDecoder.highlights(in: reader)
        #expect(reader.bytesRead < 1_024)
    }

    /// `size == 1`: the real size follows as a 64-bit field — how a camera
    /// writes an `mdat` past 4 GB.
    @Test func largeSizeAtomsAreSkippedByTheirSixtyFourBitSize() throws {
        let payload = [UInt8](repeating: 0xAB, count: 1_000)
        let mdat = MP4Fixture.largeBox("mdat", payload)
        let file = MP4Fixture.box("ftyp", Array("isom".utf8)) + mdat + MP4Fixture.box("free", Self.osmoAction5ProBody)
        #expect(try DJIHighlightDecoder.highlights(in: SpyReader(file)) == [5])
    }

    /// `size == 0` runs to the end of the file: nothing can follow it.
    @Test func anAtomToTheEndOfTheFileEndsTheWalk() throws {
        let file = MP4Fixture.box("ftyp", Array("isom".utf8)) + Self.bigEndian(0) + Array("mdat".utf8)
            + MP4Fixture.box("free", Self.osmoAction5ProBody)
        #expect(try DJIHighlightDecoder.highlights(in: SpyReader(file)).isEmpty)
    }

    @Test func aDamagedAtomSizeEndsTheWalkQuietly() throws {
        let tooSmall = MP4Fixture.box("ftyp", Array("isom".utf8)) + Self.bigEndian(4) + Array("junk".utf8)
        #expect(try DJIHighlightDecoder.highlights(in: SpyReader(tooSmall)).isEmpty)

        let pastTheEnd = MP4Fixture.box("ftyp", Array("isom".utf8)) + Self.bigEndian(1_000_000) + Array("mdat".utf8)
        #expect(try DJIHighlightDecoder.highlights(in: SpyReader(pastTheEnd)).isEmpty)
    }

    /// A big `free` (reserved space for a later moov) is skipped, not read.
    @Test func largeFreeAtomsAreNotRead() throws {
        let file = MP4Fixture.box("ftyp", Array("isom".utf8))
            + MP4Fixture.box("free", [UInt8](repeating: 0, count: 200_000))
            + MP4Fixture.box("free", Self.osmoAction5ProBody)
        let reader = SpyReader(file)
        #expect(try DJIHighlightDecoder.highlights(in: reader) == [5])
        #expect(reader.bytesRead < 1_024)
    }

    @Test func readFailuresPropagate() {
        let reader = SpyReader(Self.djiFile(highlights: Self.osmoAction5ProBody), failing: true)
        #expect(throws: SpyReader.Failure.self) {
            _ = try DJIHighlightDecoder.highlights(in: reader)
        }
    }

}

private final class SpyReader: MediaByteSource {
    struct Failure: Error {}

    let bytes: [UInt8]
    let failing: Bool
    private let read = Mutex(0)

    init(_ bytes: [UInt8], failing: Bool = false) {
        self.bytes = bytes
        self.failing = failing
    }

    var length: Int64 { Int64(bytes.count) }
    var bytesRead: Int { read.withLock { $0 } }

    func read(at offset: Int64, count: Int) throws -> Data {
        let range = offset..<(offset + Int64(count))
        if failing { throw Failure() }
        let lower = Int(min(range.lowerBound, length))
        let upper = Int(min(range.upperBound, length))
        read.withLock { $0 += upper - lower }
        return Data(bytes[lower..<upper])
    }
}
