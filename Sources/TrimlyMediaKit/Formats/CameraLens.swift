import AVFoundation
import Foundation

nonisolated extension CameraMetadata {
    /// First usable value of each QuickTime lens field, in input order.
    public struct Lens: Sendable {
        public fileprivate(set) var model: String?
        /// Physical focal length in mm from the lens model, if present.
        public fileprivate(set) var focalLength: Double?
        /// 35 mm equivalent in mm, without any control-specific limits.
        public fileprivate(set) var focalLength35mm: Double?
        public fileprivate(set) var fNumber: Double?
    }

    /// Pass asset metadata followed by video track metadata to prefer asset values.
    public static func lens(in items: [AVMetadataItem]) async -> Lens {
        func positive(_ text: Substring) -> Double? {
            guard let value = Double(text), value.isFinite, value > 0 else { return nil }
            return value
        }
        var lens = Lens()
        for item in items {
            switch item.key as? String {
            case "com.apple.quicktime.camera.lens_model" where lens.model == nil:
                guard let model = try? await item.load(.stringValue), !model.isEmpty else { continue }
                lens.model = model
                if let match = model.firstMatch(of: /(?:^|\s)(\d+(?:\.\d+)?)\s*[mM][mM]\b/) {
                    lens.focalLength = positive(match.1)
                }
            case "com.apple.quicktime.camera.focal_length.35mm_equivalent" where lens.focalLength35mm == nil:
                if let text = try? await item.load(.stringValue) {
                    lens.focalLength35mm = positive(text[...])
                }
            case "com.apple.quicktime.camera.lens_irisfnumber" where lens.fNumber == nil:
                if let text = try? await item.load(.stringValue) {
                    lens.fNumber = positive(text.hasPrefix("F") ? text.dropFirst() : text[...])
                }
            default: continue
            }
        }
        return lens
    }

    /// Insta360's private user-data thumbnail, distinct from ordinary cover art.
    public static func isCameraThumbnail(_ item: AVMetadataItem) -> Bool {
        switch item.identifier?.rawValue {
        case "uiso/nail", "udta/nail": return true
        default: break
        }
        guard item.keySpace == .isoUserData || item.keySpace == .quickTimeUserData else { return false }
        return item.key as? String == "nail" || (item.key as? NSNumber)?.uint32Value == 0x6E61_696C
    }
}
