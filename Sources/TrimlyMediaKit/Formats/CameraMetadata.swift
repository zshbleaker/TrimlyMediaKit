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

    /// Raw GoPro timestamps from both tables. A press may appear twice.
    public static func highlights(in asset: AVAsset) async -> [Double] {
        let hmmt = await atom(hmmtIdentifiers, in: asset)
        let gpmf = await settings(in: asset)
        return (hmmt.map(HiLightTagDecoder.decode) ?? []) + (gpmf.map(HiLightTagDecoder.decodeGPMF) ?? [])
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
        if (name as NSString).pathExtension.lowercased() == "insv" { return true }
        for format in [AVMetadataFormat.isoUserData, .quickTimeUserData] {
            let items = (try? await asset.loadMetadata(for: format)) ?? []
            if items.contains(where: { ["uiso/AMBA", "udta/AMBA"].contains($0.identifier?.rawValue) }) { return true }
        }
        return false
    }
}
