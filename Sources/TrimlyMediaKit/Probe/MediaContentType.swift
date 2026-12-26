import AVFoundation
import Foundation
import UniformTypeIdentifiers

/// Identify a media container by its filename and a bounded prefix of its bytes.
public nonisolated enum MediaContentType {
    /// Enough for every signature below; a transport stream needs the sync
    /// byte of its second 188-byte packet.
    public static let sniffLength = 512

    /// What `AVURLAsset` opens on this platform. macOS lists `public.mpeg`
    /// (`.mpeg`, `.mpg`); iOS, tvOS and visionOS do not.
    public static let openableTypes = Set(AVURLAsset.audiovisualContentTypes)

    /// The type a file name alone decides: only a declared (non-dynamic) type
    /// that is audiovisual. `archive.bin` or `Movie.2024` name *something*,
    /// just not media, so they still go to the bytes.
    public static func declaredMediaType(filename: String) -> UTType? {
        let ext = (filename as NSString).pathExtension
        if CameraFileExtensions.isRaw360(pathExtension: ext) { return .mpeg4Movie }
        guard !ext.isEmpty,
              let type = UTType(filenameExtension: ext),
              !type.isDynamic,
              type.conforms(to: .audiovisualContent)
        else { return nil }
        return type
    }

    /// Whether resolving this name is worth reading the file's first bytes.
    public static func needsHead(filename: String, openable: Set<UTType> = openableTypes) -> Bool {
        guard let declared = declaredMediaType(filename: filename) else { return true }
        return !openable.contains(declared)
    }

    /// Name first (when it is a media type this platform opens), then the
    /// bytes, then the name again (its type is refused, but it is the honest
    /// answer), then `.movie` — never a dynamic type.
    public static func resolve(filename: String, head: Data?, openable: Set<UTType> = openableTypes) -> UTType {
        let declared = declaredMediaType(filename: filename)
        if let declared, openable.contains(declared) { return declared }
        if let head, let sniffed = sniff(head) { return sniffed }
        return declared ?? .movie
    }

    /// Container / elementary-stream signatures AVFoundation can open.
    /// `nil` when the bytes do not say — never a guess.
    public static func sniff(_ head: Data) -> UTType? {
        let b = [UInt8](head.prefix(sniffLength))
        func ascii(_ range: Range<Int>) -> String? {
            guard range.upperBound <= b.count else { return nil }
            return String(bytes: b[range], encoding: .ascii)
        }

        // ISO base media: `size | ftyp | major brand`.
        if ascii(4..<8) == "ftyp", let brand = ascii(8..<12) {
            switch brand {
            case "qt  ": return .quickTimeMovie
            case "M4A ", "M4B ", "M4P ": return .mpeg4Audio
            default: return .mpeg4Movie
            }
        }
        // Classic QuickTime without `ftyp`: the first atom is the payload.
        if let atom = ascii(4..<8), ["moov", "mdat", "wide", "free", "skip", "pnot"].contains(atom) {
            return .quickTimeMovie
        }
        if ascii(0..<3) == "ID3" { return .mp3 }
        if ascii(0..<4) == "RIFF" {
            switch ascii(8..<12) {
            case "WAVE": return .wav
            case "AVI ": return .avi
            default: return nil
            }
        }
        if ascii(0..<4) == "FORM", let form = ascii(8..<12), form == "AIFF" || form == "AIFC" {
            return .aiff
        }
        if ascii(0..<4) == "caff" { return UTType("com.apple.coreaudio-format") }
        // MPEG-2 TS: a 0x47 sync byte every 188 bytes. One is not enough —
        // 0x47 is also an ASCII "G".
        if b.count > 188, b[0] == 0x47, b[188] == 0x47 { return .mpeg2TransportStream }
        // MPEG audio frame sync (11 set bits). Layer bits 00 is ADTS AAC;
        // anything else is an MPEG-1/2 layer, which AVFoundation reads as MP3.
        if b.count >= 2, b[0] == 0xFF, b[1] & 0xE0 == 0xE0 {
            let layer = (b[1] >> 1) & 0x03
            if layer == 0 {
                return b[1] & 0xF6 == 0xF0 ? UTType("public.aac-audio") : nil
            }
            return .mp3
        }
        return nil
    }
}
