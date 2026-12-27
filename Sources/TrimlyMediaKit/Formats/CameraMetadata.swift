import AVFoundation
import Foundation

/// Camera identifiers and settings exposed by an asset without reading its media tracks.
public nonisolated enum CameraMetadata {
    private static let hmmtIdentifiers: Set<String> = ["uiso/HMMT", "udta/HMMT"]
    private static let gpmfIdentifiers: Set<String> = ["uiso/GPMF", "udta/GPMF"]

    /// Whether this metadata item is one of GoPro's own atoms. Every model
    /// since HERO4 writes `HMMT`, marks or no marks, so finding one is what
    /// says "a GoPro recorded this".
    public static func isGoProAtom(_ identifier: AVMetadataIdentifier) -> Bool {
        hmmtIdentifiers.contains(identifier.rawValue) || gpmfIdentifiers.contains(identifier.rawValue)
    }

    /// The payload of `asset`'s `GPMF` atom: the camera's settings, and since
    /// HERO6 its highlights. Nil for anything that is not a GoPro recording.
    public static func settings(in asset: AVAsset) async -> Data? {
        await atom(gpmfIdentifiers, in: asset)
    }

    private static func atom(_ identifiers: Set<String>, in asset: AVAsset) async -> Data? {
        for format in [AVMetadataFormat.isoUserData, .quickTimeUserData] {
            let items = (try? await asset.loadMetadata(for: format)) ?? []
            for item in items where identifiers.contains(item.identifier?.rawValue ?? "") {
                if let data = try? await item.load(.dataValue) { return data }
            }
        }
        return nil
    }

    /// One import pass can share these values between camera and marker readers.
    /// Matching atoms are taken from ISO user data before QuickTime user data,
    /// in item order within each format. No asset or media bytes are retained.
    public struct RecordingHints: Sendable {
        public let software: String?
        public let settings: Data?
        public let hasAmbarellaAtom: Bool
        let hmmt: Data?

        public var highlights: [Double] {
            CameraMetadata.highlights(hmmt: hmmt, gpmf: settings)
        }

        public func mayBeInsta360(named name: String) -> Bool {
            CameraMetadata.isInsta360Name(name) || hasAmbarellaAtom
        }
    }

    public static func recordingHints(in asset: AVAsset) async -> RecordingHints {
        var hmmt: Data?
        var gpmf: Data?
        var ambarella = false
        for format in [AVMetadataFormat.isoUserData, .quickTimeUserData] {
            let items = (try? await asset.loadMetadata(for: format)) ?? []
            for item in items {
                guard let id = item.identifier?.rawValue else { continue }
                if hmmt == nil, hmmtIdentifiers.contains(id) { hmmt = try? await item.load(.dataValue) }
                if gpmf == nil, gpmfIdentifiers.contains(id) { gpmf = try? await item.load(.dataValue) }
                if ambarellaIdentifiers.contains(id) { ambarella = true }
            }
            if hmmt != nil && gpmf != nil { break }
        }
        return RecordingHints(software: await software(of: asset), settings: gpmf,
                              hasAmbarellaAtom: ambarella, hmmt: hmmt)
    }

    private static let ambarellaIdentifiers: Set<String> = ["uiso/AMBA", "udta/AMBA"]

    private static func isInsta360Name(_ name: String) -> Bool {
        (name as NSString).pathExtension.lowercased() == "insv"
    }

    /// Raw GoPro timestamps from both tables. A press may appear twice.
    public static func highlights(in asset: AVAsset) async -> [Double] {
        let hmmt = await atom(hmmtIdentifiers, in: asset)
        let gpmf = await settings(in: asset)
        return highlights(hmmt: hmmt, gpmf: gpmf)
    }

    private static func highlights(hmmt: Data?, gpmf: Data?) -> [Double] {
        (hmmt.map(HiLightTagDecoder.decode) ?? []) + (gpmf.map(HiLightTagDecoder.decodeGPMF) ?? [])
    }

    /// Whether this is the GoPro CAME identifier.
    public static func isCameraID(_ identifier: AVMetadataIdentifier) -> Bool {
        ["udta/CAME", "uiso/CAME"].contains(identifier.rawValue)
    }

    /// DJI cameras name themselves in `©too`: "DJI OsmoAction5 Pro",
    /// "DJI FLIP". Matching the vendor rather than the three models that mark
    /// highlights costs a DJI drone recording one walk that finds nothing, and
    /// means the next model needs no change here.
    public static func isDJISoftware(_ software: String?) -> Bool {
        software?.uppercased().hasPrefix("DJI") == true
    }

    public static func software(of asset: AVAsset) async -> String? {
        guard let items = try? await asset.load(.commonMetadata),
              let item = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: .commonIdentifierSoftware).first
        else { return nil }
        return try? await item.load(.stringValue)
    }

    /// The Osmo 360 signs its files "Osmo 360", without the maker's name.
    public static func isOsmoOrDJI(_ software: String?) -> Bool {
        isDJISoftware(software) || software?.uppercased().hasPrefix("OSMO") == true
    }

    /// Whether the end of the file is worth a look for Insta360's trailer. The
    /// asset names no maker; its user data has the `AMBA` atom of the Ambarella
    /// chip (MEASURED on the X5, 2026-12-22; reported for the ONE X2, ONE R,
    /// Ace Pro 2 and GO Ultra). A Studio export keeps the atom, not the trailer.
    public static func mayBeInsta360(_ asset: AVAsset, named name: String) async -> Bool {
        if isInsta360Name(name) { return true }
        for format in [AVMetadataFormat.isoUserData, .quickTimeUserData] {
            let items = (try? await asset.loadMetadata(for: format)) ?? []
            if items.contains(where: { ambarellaIdentifiers.contains($0.identifier?.rawValue ?? "") }) { return true }
        }
        return false
    }
}
