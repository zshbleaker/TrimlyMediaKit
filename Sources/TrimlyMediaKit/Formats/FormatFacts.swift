import AudioToolbox
import CoreMedia
import Foundation

/// Values from one video description, independent of the track's display geometry.
public nonisolated struct VideoFormatFacts: Sendable, Equatable {
    public let codec: MediaCodecID
    public let encodedWidth: Int
    public let encodedHeight: Int
    public let declaredBitsPerComponent: Int?
    /// Includes the ProRes fallback when the depth is absent.
    public let color: VideoColorInfo
    public let masteringDisplayColorVolume: Data?
    public let contentLightLevelInfo: Data?

    public init?(_ description: CMFormatDescription) {
        codec = MediaCodecID(description)
        guard codec.mediaType == kCMMediaType_Video else { return nil }
        let dimensions = CMVideoFormatDescriptionGetDimensions(description)
        encodedWidth = Int(dimensions.width)
        encodedHeight = Int(dimensions.height)
        let tags = CMFormatDescriptionGetExtensions(description) as? [String: Any] ?? [:]
        declaredBitsPerComponent = VideoColorInfo.declaredDepth(in: tags)
        color = VideoColorInfo.classify(extensions: tags, codecType: codec.subtype)
        masteringDisplayColorVolume = tags[kCMFormatDescriptionExtension_MasteringDisplayColorVolume as String] as? Data
        contentLightLevelInfo = tags[kCMFormatDescriptionExtension_ContentLightLevelInfo as String] as? Data
    }
}

/// An ASBD and its optional layout, copied while the format description is alive.
public nonisolated struct AudioFormatFacts: Sendable, Equatable {
    public let codec: MediaCodecID
    public let formatID: AudioFormatID
    public let formatFlags: AudioFormatFlags
    public let sampleRate: Double?
    public let channelCount: Int?
    public let bitsPerChannel: Int?
    public let framesPerPacket: Int?
    public let layoutTag: AudioChannelLayoutTag?
    public let channelLabels: [AudioChannelLabel]
    /// Complete layout only, suitable for passing back to an encoder.
    public let channelLayout: Data?

    public init?(_ description: CMFormatDescription) {
        codec = MediaCodecID(description)
        guard codec.mediaType == kCMMediaType_Audio,
              let stream = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee else { return nil }
        formatID = stream.mFormatID
        formatFlags = stream.mFormatFlags
        sampleRate = stream.mSampleRate.isFinite && stream.mSampleRate > 0 ? stream.mSampleRate : nil
        channelCount = stream.mChannelsPerFrame > 0 ? Int(stream.mChannelsPerFrame) : nil
        bitsPerChannel = stream.mBitsPerChannel > 0 ? Int(stream.mBitsPerChannel) : nil
        framesPerPacket = stream.mFramesPerPacket > 0 ? Int(stream.mFramesPerPacket) : nil
        var size = 0
        let layout = CMAudioFormatDescriptionGetChannelLayout(description, sizeOut: &size)
        let bytes = layout.map { UnsafeRawBufferPointer(start: $0, count: max(0, size)) }
        (layoutTag, channelLabels, channelLayout) = Self.readLayout(bytes)
    }

    static func readLayout(_ bytes: UnsafeRawBufferPointer?) -> (AudioChannelLayoutTag?, [AudioChannelLabel], Data?) {
        guard let bytes, let offset = MemoryLayout<AudioChannelLayout>.offset(of: \.mChannelDescriptions),
              let countOffset = MemoryLayout<AudioChannelLayout>.offset(of: \.mNumberChannelDescriptions),
              bytes.count >= offset else { return (nil, [], nil) }
        let tag = bytes.loadUnaligned(as: AudioChannelLayoutTag.self)
        let declared = Int(bytes.loadUnaligned(fromByteOffset: countOffset, as: UInt32.self))
        let stride = MemoryLayout<AudioChannelDescription>.stride
        let available = (bytes.count - offset) / stride
        // Core Audio layout tags reserve 16 bits for a channel count.
        guard bytes.count <= offset + stride * Int(UInt16.max) else { return (tag, [], nil) }
        var labels: [AudioChannelLabel] = []
        if tag == kAudioChannelLayoutTag_UseChannelDescriptions {
            for index in 0..<min(available, declared) {
                labels.append(bytes.loadUnaligned(fromByteOffset: offset + index * stride,
                                                  as: AudioChannelDescription.self).mChannelLabel)
            }
        }
        return (tag, labels, declared <= available ? Data(bytes) : nil)
    }
}

/// The sample format alone does not fix where the timecode starts on a timeline.
public nonisolated struct TimecodeFormatFacts: Sendable, Equatable {
    public let codec: MediaCodecID
    public let frameQuanta: Int
    public let flags: UInt32
    public let frameDuration: CMTime

    public init?(_ description: CMFormatDescription) {
        codec = MediaCodecID(description)
        guard codec.mediaType == kCMMediaType_TimeCode else { return nil }
        frameQuanta = Int(CMTimeCodeFormatDescriptionGetFrameQuanta(description))
        flags = CMTimeCodeFormatDescriptionGetTimeCodeFlags(description)
        frameDuration = CMTimeCodeFormatDescriptionGetFrameDuration(description)
    }
}

/// A signed big-endian tmcd or tc64 frame number, before timeline adjustments.
public nonisolated struct TimecodeSample: Sendable, Equatable {
    public let frameNumber: Int64
    public let isDropFrame: Bool

    public init?(data: Data, subtype: FourCharCode, flags: UInt32) {
        switch subtype {
        case kCMTimeCodeFormatType_TimeCode32 where data.count >= 4:
            frameNumber = Int64(data.withUnsafeBytes { $0.loadUnaligned(as: Int32.self).bigEndian })
        case kCMTimeCodeFormatType_TimeCode64 where data.count >= 8:
            frameNumber = data.withUnsafeBytes { $0.loadUnaligned(as: Int64.self).bigEndian }
        default: return nil
        }
        isDropFrame = flags & UInt32(kCMTimeCodeFlag_DropFrame) != 0
    }
}
