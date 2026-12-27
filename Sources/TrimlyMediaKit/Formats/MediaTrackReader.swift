@preconcurrency import AVFoundation
import CoreMedia
import CoreGraphics

/// A snapshot of one description in the track's original order. Even descriptions
/// with no readable ASBD keep their identity and position.
public nonisolated struct TrackFormat: Sendable, Equatable {
    public let codec: MediaCodecID
    public let video: VideoFormatFacts?
    public let audio: AudioFormatFacts?

    public init(_ description: CMFormatDescription) {
        codec = MediaCodecID(description)
        video = codec.mediaType == kCMMediaType_Video ? VideoFormatFacts(description) : nil
        audio = codec.mediaType == kCMMediaType_Audio ? AudioFormatFacts(description) : nil
    }
}

/// Independently requested properties of the supplied AVFoundation track.
/// These describe that track, even when it is a virtual representation of
/// another container. None of these operations walks a sample table.
public nonisolated enum MediaTrackReader {
    public static func formats(of track: AVAssetTrack) async throws -> [TrackFormat] {
        try await track.load(.formatDescriptions).map(TrackFormat.init)
    }

    /// A cheaper query for callers interested only in exact subtypes.
    public static func codecs(of track: AVAssetTrack) async throws -> [MediaCodecID] {
        try await track.load(.formatDescriptions).map(MediaCodecID.init)
    }

    public static func estimatedDataRate(of track: AVAssetTrack) async throws -> Double? {
        let rate = try await track.load(.estimatedDataRate)
        return rate.isFinite && rate > 0 ? Double(rate) : nil
    }

    public static func containsStereoMultiviewVideo(_ track: AVAssetTrack) async throws -> Bool {
        try await track.load(.mediaCharacteristics).contains(.containsStereoMultiviewVideo)
    }

    public struct Geometry: Sendable, Equatable {
        public let naturalSize: CGSize?
        public let preferredTransform: CGAffineTransform?
    }

    /// Independent failures remain nil. A missing transform never implies identity.
    public static func geometry(of track: AVAssetTrack) async -> Geometry {
        async let size = try? track.load(.naturalSize)
        async let transform = try? track.load(.preferredTransform)
        return await Geometry(naturalSize: size, preferredTransform: transform)
    }

    /// Each available association keeps its own result. A failure for one
    /// type does not discard another type's targets.
    public static func associatedTrackIDs(
        of track: AVAssetTrack, types: [AVAssetTrack.AssociationType]
    ) async throws -> [AVAssetTrack.AssociationType: [CMPersistentTrackID]] {
        let available = Set(try await track.load(.availableTrackAssociationTypes))
        var ids: [AVAssetTrack.AssociationType: [CMPersistentTrackID]] = [:]
        for type in types where available.contains(type) {
            ids[type] = (try? await track.loadAssociatedTracks(ofType: type).map(\.trackID)) ?? []
        }
        return ids
    }

    /// Empty or mixed descriptions cannot establish a boxed metadata track.
    public static func isBoxedMetadata(subtypes: [FourCharCode]) -> Bool {
        !subtypes.isEmpty && subtypes.allSatisfy { $0 == kCMMetadataFormatType_Boxed }
    }
}
