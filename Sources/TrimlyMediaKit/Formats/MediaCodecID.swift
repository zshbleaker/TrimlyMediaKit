import CoreMedia
import Foundation

/// Exact identity of a format. A display name can cover several subtypes.
public nonisolated struct MediaCodecID: Hashable, Sendable {
    public let mediaType: CMMediaType
    public let subtype: FourCharCode

    public init(mediaType: CMMediaType, subtype: FourCharCode) {
        self.mediaType = mediaType
        self.subtype = subtype
    }

    public init(_ description: CMFormatDescription) {
        self.init(mediaType: CMFormatDescriptionGetMediaType(description),
                  subtype: CMFormatDescriptionGetMediaSubType(description))
    }

    /// Preserves case and padding. Numeric pixel formats need not be text.
    public var fourCC: String? {
        withUnsafeBytes(of: subtype.bigEndian) { bytes in
            guard bytes.allSatisfy({ (32...126).contains($0) }) else { return nil }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    public var code: String { fourCC ?? String(format: "0x%08X", subtype) }

    public enum Family: String, Sendable {
        case h264 = "H.264", hevc = "HEVC", proRes = "ProRes", mpeg4 = "MPEG-4"
        case vp9 = "VP9", vp8 = "VP8", av1 = "AV1", mjpeg = "MJPEG"
        case aac = "AAC", ac3 = "AC-3", eac3 = "E-AC-3", alac = "ALAC", flac = "FLAC"
        case apac = "APAC", opus = "Opus", mp3 = "MP3", pcm = "PCM"
        case muLaw = "μ-law", aLaw = "A-law", amr = "AMR", qdm2 = "QDM2"
    }

    public var family: Family? {
        switch mediaType {
        case kCMMediaType_Video:
            if proRes != nil { return .proRes }
            switch fourCC {
            case "avc1", "avc3": return .h264
            case "hvc1", "hev1", "dvh1", "dvhe": return .hevc
            case "mp4v": return .mpeg4
            case "vp09": return .vp9
            case "vp08": return .vp8
            case "av01": return .av1
            case "jpeg": return .mjpeg
            default: return nil
            }
        case kCMMediaType_Audio:
            switch fourCC {
            case "aac ", "mp4a": return .aac
            case "ac-3": return .ac3
            case "ec-3": return .eac3
            case "alac": return .alac
            case "flac", "fLaC": return .flac
            case "apac": return .apac
            case "Opus", "opus": return .opus
            case ".mp3": return .mp3
            case "lpcm", "twos", "sowt", "in24", "in32", "fl32", "fl64", "raw ": return .pcm
            case "ulaw": return .muLaw
            case "alaw": return .aLaw
            case "samr": return .amr
            case "QDM2": return .qdm2
            default: return nil
            }
        default: return nil
        }
    }

    public enum ProRes: String, Sendable {
        case proxy = "422 Proxy", lt = "422 LT", standard = "422", hq = "422 HQ"
        case proRes4444 = "4444", xq = "4444 XQ", raw = "RAW", rawHQ = "RAW HQ"

        var impliedDepth: Int {
            switch self {
            case .proRes4444, .xq: 12
            default: 10
            }
        }
    }

    public var proRes: ProRes? {
        guard mediaType == kCMMediaType_Video else { return nil }
        switch subtype {
        case kCMVideoCodecType_AppleProRes422Proxy: return .proxy
        case kCMVideoCodecType_AppleProRes422LT: return .lt
        case kCMVideoCodecType_AppleProRes422: return .standard
        case kCMVideoCodecType_AppleProRes422HQ: return .hq
        case kCMVideoCodecType_AppleProRes4444: return .proRes4444
        case kCMVideoCodecType_AppleProRes4444XQ: return .xq
        case kCMVideoCodecType_AppleProResRAW: return .raw
        case kCMVideoCodecType_AppleProResRAWHQ: return .rawHQ
        default: return nil
        }
    }

    public var name: String? {
        if let proRes { return "ProRes \(proRes.rawValue)" }
        return family?.rawValue
    }
}
