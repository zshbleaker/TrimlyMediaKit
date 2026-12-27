import AVFoundation
import CoreMedia

/// One unscaled edit. Sample cursors use media time, readers and compositions
/// use asset time. Point conversions allow preroll. Windows are half-open.
public nonisolated struct TrackTimeMapping: Sendable, Equatable {
    public let mediaRange: CMTimeRange
    public let assetRange: CMTimeRange
    public let offset: CMTime

    /// Empty edits may surround the one presented segment.
    public init?(segments: [AVAssetTrackSegment]) {
        var edits = segments.lazy.filter { !$0.isEmpty }.makeIterator()
        guard let first = edits.next(), edits.next() == nil else { return nil }
        self.init(first.timeMapping)
    }

    public init?(_ edit: CMTimeMapping) {
        let source = edit.source
        let target = edit.target
        guard source.isValid, target.isValid,
              source.start.isNumeric, target.start.isNumeric,
              source.end.isNumeric, target.end.isNumeric,
              source.start.epoch == 0, target.start.epoch == 0,
              source.duration.isNumeric, source.duration > .zero,
              source.duration == target.duration else { return nil }
        let delta = target.start - source.start
        guard delta.isNumeric, source.start + delta == target.start,
              target.start - delta == source.start else { return nil }
        mediaRange = source
        assetRange = target
        offset = delta
    }

    public func mediaTime(forAssetTime time: CMTime) -> CMTime { time - offset }
    public func assetTime(forMediaTime time: CMTime) -> CMTime { time + offset }

    /// Only the presented part of a selection. Returns nil for gaps and empty cuts.
    public func mediaRange(forAssetRange range: CMTimeRange) -> CMTimeRange? {
        let visible = assetRange.intersection(range)
        guard visible.isValid, !visible.isEmpty, visible.duration.isNumeric else { return nil }
        let start = mediaTime(forAssetTime: visible.start)
        guard start.isNumeric else { return nil }
        return CMTimeRange(start: start, duration: visible.duration)
    }
}
