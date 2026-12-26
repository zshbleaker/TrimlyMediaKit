import Foundation
import Testing
import TrimlyMediaKit
import UniformTypeIdentifiers

@Suite("Media content type")
struct MediaContentTypeTests {

    // MARK: Header fixtures

    private static func bytes(_ ascii: String) -> [UInt8] { Array(ascii.utf8) }

    /// `size | "ftyp" | brand | minor version | compatible brand`.
    private static func ftyp(_ brand: String) -> Data {
        Data([0, 0, 0, 20] + bytes("ftyp") + bytes(brand) + [0, 0, 0, 0] + bytes(brand))
    }

    private static let quickTimeHead = ftyp("qt  ")
    private static let mp4Head = ftyp("isom")
    private static let m4aHead = ftyp("M4A ")
    /// A classic QuickTime file with no `ftyp`: the first atom is `moov`.
    private static let bareMoovHead = Data([0, 0, 0, 8] + bytes("moov") + [0, 0, 0, 8] + bytes("mvhd"))
    private static let id3Head = Data(bytes("ID3") + [4, 0, 0, 0, 0, 0, 0])
    /// MPEG-1 Layer III frame header, 128 kbps / 44.1 kHz, no ID3 tag.
    private static let mp3FrameHead = Data([0xFF, 0xFB, 0x90, 0x64, 0, 0, 0, 0])
    /// ADTS AAC frame header (layer bits 00).
    private static let adtsHead = Data([0xFF, 0xF1, 0x50, 0x80, 0x02, 0x1F, 0xFC])
    private static let wavHead = Data(bytes("RIFF") + [0x24, 0, 0, 0] + bytes("WAVE") + bytes("fmt "))
    private static let aviHead = Data(bytes("RIFF") + [0x24, 0, 0, 0] + bytes("AVI ") + bytes("LIST"))
    private static let aiffHead = Data(bytes("FORM") + [0, 0, 0, 0x24] + bytes("AIFF") + bytes("COMM"))
    private static let cafHead = Data(bytes("caff") + [0, 1, 0, 0])

    /// Two 188-byte transport packets, each starting with the 0x47 sync byte.
    private static let transportStreamHead: Data = {
        var packet = [UInt8](repeating: 0xFF, count: 188)
        packet[0] = 0x47
        return Data(packet + packet)
    }()

    private static let noise = Data([0x13, 0x37, 0xC0, 0xDE, 0x00, 0x42, 0x99, 0x01, 0x02, 0x03, 0x04, 0x05])

    // MARK: Sniffing

    @Test("container signatures are recognised from the first bytes")
    func sniffsContainers() {
        #expect(MediaContentType.sniff(Self.quickTimeHead) == .quickTimeMovie)
        #expect(MediaContentType.sniff(Self.mp4Head) == .mpeg4Movie)
        #expect(MediaContentType.sniff(Self.m4aHead) == .mpeg4Audio)
        #expect(MediaContentType.sniff(Self.bareMoovHead) == .quickTimeMovie)
        #expect(MediaContentType.sniff(Self.id3Head) == .mp3)
        #expect(MediaContentType.sniff(Self.mp3FrameHead) == .mp3)
        #expect(MediaContentType.sniff(Self.adtsHead) == UTType("public.aac-audio"))
        #expect(MediaContentType.sniff(Self.wavHead) == .wav)
        #expect(MediaContentType.sniff(Self.aviHead) == .avi)
        #expect(MediaContentType.sniff(Self.aiffHead) == .aiff)
        #expect(MediaContentType.sniff(Self.cafHead) == UTType("com.apple.coreaudio-format"))
        #expect(MediaContentType.sniff(Self.transportStreamHead) == .mpeg2TransportStream)
    }

    @Test("unknown, empty and truncated heads are not guessed at")
    func sniffDeclinesWhatItCannotName() {
        #expect(MediaContentType.sniff(Self.noise) == nil)
        #expect(MediaContentType.sniff(Data()) == nil)
        #expect(MediaContentType.sniff(Data(Self.bytes("RIF"))) == nil)
        // One sync byte is not a transport stream: 0x47 is also just a "G".
        #expect(MediaContentType.sniff(Data([0x47] + [UInt8](repeating: 0, count: 200))) == nil)
    }

    // MARK: Resolution

    @Test("a media extension decides without reading a byte")
    func mediaExtensionDecides() {
        #expect(!MediaContentType.needsHead(filename: "clip.mov"))
        #expect(!MediaContentType.needsHead(filename: "song.MP3"))
        #expect(MediaContentType.resolve(filename: "clip.mp4", head: nil) == .mpeg4Movie)
        #expect(MediaContentType.resolve(filename: "clip.mov", head: nil) == .quickTimeMovie)
        // The name wins over the bytes when the name is a media type.
        #expect(MediaContentType.resolve(filename: "clip.mov", head: Self.mp4Head) == .quickTimeMovie)
    }

    @Test("an unknown, missing or non-media extension is decided by the bytes")
    func ambiguousNamesSniff() {
        for name in ["clip.xyz", "clip", "archive.bin", "Movie.2024"] {
            #expect(MediaContentType.needsHead(filename: name), "\(name)")
        }
        #expect(MediaContentType.resolve(filename: "clip.xyz", head: Self.quickTimeHead) == .quickTimeMovie)
        #expect(MediaContentType.resolve(filename: "clip", head: Self.id3Head) == .mp3)
        #expect(MediaContentType.resolve(filename: "archive.bin", head: Self.wavHead) == .wav)
        #expect(MediaContentType.resolve(filename: "Movie.2024", head: Self.transportStreamHead) == .mpeg2TransportStream)
    }

    /// WhatsApp exports voice messages as MP3 named `.mpeg`, which is the
    /// MPEG movie type. iOS does not open that type, so trusting the name
    /// refused a file it can play. (2026-12-26, iPad over SMB)
    @Test("a media type this platform cannot open does not decide: the bytes do")
    func unopenableNamesSniff() {
        let iOSTypes: Set<UTType> = [.mp3, .mpeg4Movie, .quickTimeMovie]
        /// MPEG-2 Layer III, 48 kbps / 16 kHz: the first bytes of such a file.
        let whatsAppHead = Data([0xFF, 0xF3, 0x68, 0x64, 0x00, 0x0D, 0x14, 0xDB])
        for name in ["voice.mpeg", "voice.MPG"] {
            #expect(MediaContentType.needsHead(filename: name, openable: iOSTypes), "\(name)")
            #expect(MediaContentType.resolve(filename: name, head: whatsAppHead, openable: iOSTypes) == .mp3)
            // Not taken for audio: a renamed MP4 would lose its picture.
            #expect(MediaContentType.resolve(filename: name, head: Self.mp4Head, openable: iOSTypes) == .mpeg4Movie)
            // A real MPEG program stream, or an unreadable head: the name's type.
            let programStream = Data([0x00, 0x00, 0x01, 0xBA, 0x21, 0x00, 0x01, 0x00])
            #expect(MediaContentType.resolve(filename: name, head: programStream, openable: iOSTypes) == .mpeg)
            #expect(MediaContentType.resolve(filename: name, head: nil, openable: iOSTypes) == .mpeg)
        }
        #expect(!MediaContentType.needsHead(filename: "clip.mov", openable: iOSTypes))
        // macOS opens the type itself and keeps deciding by the name.
        #expect(!MediaContentType.needsHead(filename: "voice.mpeg", openable: iOSTypes.union([.mpeg])))
    }

    @Test("with nothing to go on the answer is a movie, never a dynamic type")
    func fallbackIsMovie() {
        for (name, head) in [("clip.xyz", nil), ("clip", nil), ("clip.xyz", Self.noise)] as [(String, Data?)] {
            let type = MediaContentType.resolve(filename: name, head: head)
            #expect(type == .movie, "\(name)")
            #expect(!type.isDynamic, "\(name)")
        }
    }
}
