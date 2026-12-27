import AVFoundation
import Foundation

extension CameraMetadata {
    /// Format order and item order are those of the asset. Callers choose
    /// whether to fall back to unscoped metadata or append video track items.
    public static func items(in asset: AVAsset) async -> [AVMetadataItem] {
        var items: [AVMetadataItem] = []
        for format in (try? await asset.load(.availableMetadataFormats)) ?? [] {
            if let loaded = try? await asset.loadMetadata(for: format) {
                items.append(contentsOf: loaded)
            }
        }
        return items
    }

    public static func items(in track: AVAssetTrack) async -> [AVMetadataItem] {
        var items: [AVMetadataItem] = []
        for format in (try? await track.load(.availableMetadataFormats)) ?? [] {
            if let loaded = try? await track.loadMetadata(for: format) {
                items.append(contentsOf: loaded)
            }
        }
        return items
    }

    /// A CAME atom may include zero bytes. Keep the entire payload available
    /// separately from its null-terminated spelling for legacy chapter matching.
    public struct GoProIdentifier: Sendable, Equatable {
        public let payload: Data

        public init(payload: Data) { self.payload = payload }

        /// Preserve opaque identifiers, including embedded zero bytes. Only
        /// remove a NUL suffix from an otherwise printable ASCII identifier.
        public var matchingBytes: Data? {
            guard let end = payload.lastIndex(where: { $0 != 0 }) else { return nil }
            let prefix = payload[...end]
            if prefix.count < payload.count, prefix.allSatisfy({ (32...126).contains($0) }) {
                return Data(prefix)
            }
            return payload
        }

        public var nullTerminatedPrefix: Data? {
            let prefix = payload.prefix { $0 != 0 }
            return prefix.isEmpty ? nil : Data(prefix)
        }
    }

    /// Every item that says where the media was shot: the ISO 6709 point in
    /// each keyspace, and Apple's `com.apple.quicktime.location.*` companions
    /// (accuracy, name, body, …), which would contradict a replaced point.
    public static func isLocationItem(_ item: AVMetadataItem) -> Bool {
        if item.identifier == .commonIdentifierLocation
            || item.identifier == .quickTimeMetadataLocationISO6709
            || item.identifier == .quickTimeUserDataLocationISO6709 {
            return true
        }
        if item.commonKey == .commonKeyLocation { return true }
        guard let key = item.key as? NSString else { return false }
        let string = key as String
        return string == AVMetadataKey.commonKeyLocation.rawValue
            || string == AVMetadataKey.quickTimeUserDataKeyLocationISO6709.rawValue
            || string.hasPrefix("com.apple.quicktime.location.")
    }

    public static func isCreationDateItem(_ item: AVMetadataItem) -> Bool {
        if item.identifier == .commonIdentifierCreationDate
            || item.identifier == .quickTimeMetadataCreationDate
            || item.identifier == .quickTimeUserDataCreationDate
            || item.identifier == .isoUserDataDate {
            return true
        }
        if item.commonKey == .commonKeyCreationDate { return true }

        let creationDateKeys: Set<String> = [
            AVMetadataKey.commonKeyCreationDate.rawValue,
            AVMetadataKey.quickTimeMetadataKeyCreationDate.rawValue,
            AVMetadataKey.quickTimeUserDataKeyCreationDate.rawValue,
            AVMetadataKey.isoUserDataKeyDate.rawValue
        ]
        guard let key = item.key as? NSString else { return false }
        return creationDateKeys.contains(key as String)
    }

    /// Returns the fixed UTC offset carried by an ISO-8601 creation-date
    /// string. A `Date` stores only an instant, so this must be captured before
    /// AVFoundation normalizes the value to UTC.
    public static func timeZoneOffsetSeconds(in value: String) -> Int? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("Z") || trimmed.hasSuffix("z") { return 0 }

        let pattern = #"([+-])(\d{2}):?(\d{2})$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..., in: trimmed)
              ),
              let signRange = Range(match.range(at: 1), in: trimmed),
              let hourRange = Range(match.range(at: 2), in: trimmed),
              let minuteRange = Range(match.range(at: 3), in: trimmed),
              let hours = Int(trimmed[hourRange]),
              let minutes = Int(trimmed[minuteRange]),
              hours <= 23,
              minutes <= 59 else {
            return nil
        }

        let sign = trimmed[signRange] == "+" ? 1 : -1
        return sign * (hours * 60 + minutes) * 60
    }
}
