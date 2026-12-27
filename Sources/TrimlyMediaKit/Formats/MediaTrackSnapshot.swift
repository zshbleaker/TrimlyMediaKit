@preconcurrency import AVFoundation
import CoreGraphics
import CoreMedia

/// A successful empty list is .value([]). A missing optional declaration
/// on a track that exists is .undeclared. No underlying error crosses tasks.
public nonisolated enum TrackRead<Value: Sendable & Equatable>: Sendable, Equatable {
    case notRequested
    case failed
    case undeclared
    case value(Value)

    public var loaded: Value? {
        guard case let .value(value) = self else { return nil }
        return value
    }
}

public nonisolated enum MediaTrackField: Sendable, Hashable {
    case formats, isEnabled, timeRange, naturalTimeScale
    case naturalSize, preferredTransform, nominalFrameRate, minFrameDuration
    case estimatedDataRate, languageCode, containsStereoMultiviewVideo
}

/// The identity is always present. Every other field is opt-in.
public nonisolated struct MediaTrackSnapshot: Sendable, Equatable {
    public let trackID: CMPersistentTrackID
    public let mediaType: AVMediaType
    public let formats: TrackRead<[TrackFormat]>
    public let isEnabled: TrackRead<Bool>
    public let timeRange: TrackRead<CMTimeRange>
    public let naturalTimeScale: TrackRead<CMTimeScale>
    public let naturalSize: TrackRead<CGSize>
    public let preferredTransform: TrackRead<CGAffineTransform>
    public let nominalFrameRate: TrackRead<Float>
    public let minFrameDuration: TrackRead<CMTime>
    public let estimatedDataRate: TrackRead<Double>
    public let languageCode: TrackRead<String>
    public let containsStereoMultiviewVideo: TrackRead<Bool>

    /// A metadata-only estimate using just the requested timing fields.
    public var frameDuration: CMTime? {
        VideoTrackTiming.frameDuration(shortest: minFrameDuration.loaded, rate: nominalFrameRate.loaded, samples: [])
    }
}

extension MediaTrackReader {
    public enum Selection: Sendable { case none, first, all }

    public enum Request: Equatable, Sendable {
        case tracks(AVMediaType)
        case property(CMPersistentTrackID, MediaTrackField)
    }

    /// Observes the AVFoundation requests issued by tracks and snapshot in
    /// this task. Cache hits count too. No file names or field values are sent.
    @TaskLocal public static var onRequest: (@Sendable (Request) -> Void)?

    /// Only the selected tracks have their properties queried, in source
    /// order, including disabled alternates. No sample cursors or associations.
    public static func tracks(
        in asset: AVAsset, mediaType: AVMediaType, selection: Selection, fields: Set<MediaTrackField>
    ) async -> TrackRead<[MediaTrackSnapshot]> {
        guard selection != .none else { return .notRequested }
        onRequest?(.tracks(mediaType))
        guard let tracks = try? await asset.loadTracks(withMediaType: mediaType) else { return .failed }
        var result: [MediaTrackSnapshot] = []
        for track in tracks {
            result.append(await snapshot(of: track, fields: fields))
            if selection == .first { break }
        }
        return .value(result)
    }

    public static func snapshot(
        of track: AVAssetTrack, fields: Set<MediaTrackField>
    ) async -> MediaTrackSnapshot {
        let id = track.trackID
        func read<T>(_ field: MediaTrackField, _ load: () async throws -> T?) async -> TrackRead<T> {
            guard fields.contains(field) else { return .notRequested }
            onRequest?(.property(id, field))
            do {
                guard let value = try await load() else { return .undeclared }
                return .value(value)
            } catch {
                return .failed
            }
        }
        return await MediaTrackSnapshot(
            trackID: id, mediaType: track.mediaType,
            formats: read(.formats) { try await formats(of: track) },
            isEnabled: read(.isEnabled) { try await isEnabled(track) },
            timeRange: read(.timeRange) { try await timeRange(of: track) },
            naturalTimeScale: read(.naturalTimeScale) {
                let scale = try await naturalTimeScale(of: track)
                return scale > 0 ? scale : nil
            },
            naturalSize: read(.naturalSize) { try await track.load(.naturalSize) },
            preferredTransform: read(.preferredTransform) { try await track.load(.preferredTransform) },
            nominalFrameRate: read(.nominalFrameRate) {
                let rate = try await track.load(.nominalFrameRate)
                return rate.isFinite && rate > 0 ? rate : nil
            },
            minFrameDuration: read(.minFrameDuration) {
                let duration = try await track.load(.minFrameDuration)
                return duration.isNumeric && duration.value > 0 ? duration : nil
            },
            estimatedDataRate: read(.estimatedDataRate) { try await estimatedDataRate(of: track) },
            languageCode: read(.languageCode) { try await languageCode(of: track) },
            containsStereoMultiviewVideo: read(.containsStereoMultiviewVideo) {
                try await containsStereoMultiviewVideo(track)
            }
        )
    }

    // A writer may need to propagate the original error.
    public static func isEnabled(_ track: AVAssetTrack) async throws -> Bool {
        try await track.load(.isEnabled)
    }

    public static func timeRange(of track: AVAssetTrack) async throws -> CMTimeRange {
        try await track.load(.timeRange)
    }

    public static func naturalTimeScale(of track: AVAssetTrack) async throws -> CMTimeScale {
        try await track.load(.naturalTimeScale)
    }

    public static func languageCode(of track: AVAssetTrack) async throws -> String? {
        try await track.load(.languageCode)
    }
}
