import AVFoundation
import Testing
import TrimlyMediaKit

struct FormatFactsTests {
    @Test func exactIdentityAndSharedNames() {
        func video(_ code: UInt32) -> MediaCodecID { MediaCodecID(mediaType: kCMMediaType_Video, subtype: code) }
        func audio(_ code: UInt32) -> MediaCodecID { MediaCodecID(mediaType: kCMMediaType_Audio, subtype: code) }
        let hevc = video(0x68766331)
        let hev1 = video(0x68657631)
        #expect(hevc != hev1 && hevc.family == hev1.family && hevc.family == .hevc)
        #expect(video(kCMVideoCodecType_DolbyVisionHEVC).family == .hevc)
        #expect(video(kCMVideoCodecType_AppleProResRAW).name == "ProRes RAW")
        #expect(audio(kAudioFormatMPEG4AAC).fourCC == "aac ")
        #expect(audio(0x6D703461).family == .aac)
        #expect(audio(kAudioFormatAPAC).family == .apac)
        #expect(audio(kAudioFormatAC3).family == .ac3)
        #expect(audio(kCMVideoCodecType_AV1).family == nil)
        #expect(video(0x41563031).family == nil)
        #expect(video(0x41563031).fourCC == "AV01")
        #expect(video(32).fourCC == nil && video(32).code == "0x00000020")
        #expect(video(0x7F414243).fourCC == nil)
        #expect(video(0xFFFFFFFF).code == "0xFFFFFFFF")
    }

    @Test func depthAndColorFromOneDescription() throws {
        for (codec, declared, effective) in [
            (kCMVideoCodecType_AppleProRes422, nil, 10),
            (kCMVideoCodecType_AppleProRes4444, nil, 12),
            (kCMVideoCodecType_HEVC, nil, nil),
            (kCMVideoCodecType_HEVC, 10, 10),
            (kCMVideoCodecType_AppleProRes4444, 10, 10)
        ] as [(FourCharCode, Int?, Int?)] {
            var tags: [String: Any] = [kCVImageBufferLogTransferFunctionKey as String: "FutureLog"]
            tags[kCMFormatDescriptionExtension_BitsPerComponent as String] = declared
            tags[kCMFormatDescriptionExtension_ContentLightLevelInfo as String] = Data([1, 2, 3, 4])
            var desc: CMFormatDescription?
            let status = CMVideoFormatDescriptionCreate(allocator: nil, codecType: codec, width: 1280, height: 720,
                                                        extensions: tags as CFDictionary, formatDescriptionOut: &desc)
            #expect(status == noErr)
            let format = TrackFormat(try #require(desc))
            let facts = try #require(format.video)
            #expect(format.audio == nil && facts.codec.subtype == codec)
            #expect(facts.encodedWidth == 1280 && facts.encodedHeight == 720)
            #expect(facts.declaredBitsPerComponent == declared)
            #expect(facts.color.bitsPerComponent == effective)
            #expect(facts.color.knownLogTransfer == nil && facts.color.logTransferFunction == "FutureLog")
            #expect(facts.contentLightLevelInfo == Data([1, 2, 3, 4]))
        }
        for tag in [VideoColorInfo.LogTransfer.appleLog, .appleLog2] {
            let color = VideoColorInfo.classify(extensions: [kCVImageBufferLogTransferFunctionKey as String: tag.rawValue])
            #expect(color.knownLogTransfer == tag)
        }
    }

    @Test func pcmLayout() throws {
        let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_MPEG_5_1_A))
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channelLayout: layout)
        let facts = try #require(AudioFormatFacts(format.formatDescription))
        #expect(facts.codec.family == .pcm && facts.formatID == kAudioFormatLinearPCM)
        #expect(facts.sampleRate == 48_000 && facts.channelCount == 6 && facts.bitsPerChannel == 32)
        #expect(facts.framesPerPacket == 1 && facts.layoutTag == kAudioChannelLayoutTag_MPEG_5_1_A)
        #expect(facts.channelLayout != nil && facts.channelLabels.isEmpty)
    }

    @Test func signedTimecode() {
        let sample = TimecodeSample(data: Data(repeating: 255, count: 4),
                                    subtype: kCMTimeCodeFormatType_TimeCode32, flags: UInt32(kCMTimeCodeFlag_DropFrame))
        #expect(sample?.frameNumber == -1 && sample?.isDropFrame == true)
        #expect(TimecodeSample(data: Data(count: 7), subtype: kCMTimeCodeFormatType_TimeCode64, flags: 0) == nil)
    }

    @Test func editsAreHalfOpenAndAllowPreroll() throws {
        func time(_ ticks: Int64) -> CMTime { CMTime(value: ticks, timescale: 30) }
        let media = CMTimeRange(start: time(5), duration: time(20))
        let asset = CMTimeRange(start: time(15), duration: time(20))
        let edit = try #require(TrackTimeMapping(CMTimeMapping(source: media, target: asset)))
        #expect(edit.mediaTime(forAssetTime: time(15)) == time(5))
        #expect(edit.assetTime(forMediaTime: .zero) == time(10))
        #expect(edit.mediaRange(forAssetRange: CMTimeRange(start: .zero, end: time(15))) == nil)
        #expect(edit.mediaRange(forAssetRange: CMTimeRange(start: time(35), end: time(40))) == nil)
        #expect(edit.mediaRange(forAssetRange: CMTimeRange(start: .zero, end: time(50))) == media)
        #expect(TrackTimeMapping(CMTimeMapping(source: media, target: .invalid)) == nil)
        #expect(TrackTimeMapping(CMTimeMapping(source: media, target: CMTimeRange(start: .zero, duration: time(19)))) == nil)
        #expect(TrackTimeMapping(segments: []) == nil)
    }

    @Test func cameraEvidenceIsLossless() {
        let payload = Data([1, 2, 3, 4, 0, 5, 6, 0])
        let id = CameraMetadata.GoProIdentifier(payload: payload)
        #expect(id.payload == payload)
        #expect(id.nullTerminatedPrefix == Data([1, 2, 3, 4]))
        #expect(CameraMetadata.GoProIdentifier(payload: Data([0, 0])).nullTerminatedPrefix == nil)
        #expect(CameraMetadata.timeZoneOffsetSeconds(in: "2026-01-02T00:00:00-04:30") == -16200)
        #expect(CameraMetadata.timeZoneOffsetSeconds(in: "2026-01-02T00:00:00+2460") == nil)
    }

    @Test func compositionEdits() {
        func range(_ start: Int64) -> CMTimeRange {
            CMTimeRange(start: CMTime(value: start, timescale: 30), duration: CMTime(value: 10, timescale: 30))
        }
        let empty = AVCompositionTrackSegment(timeRange: range(0))
        let segment = AVCompositionTrackSegment(url: URL(fileURLWithPath: "/synthetic.mov"), trackID: 1,
                                                sourceTimeRange: range(5), targetTimeRange: range(10))
        #expect(TrackTimeMapping(segments: [empty]) == nil)
        #expect(TrackTimeMapping(segments: [empty, segment])?.offset == CMTime(value: 5, timescale: 30))
        #expect(TrackTimeMapping(segments: [segment, segment]) == nil)
    }
}
