import AVFoundation
import Synchronization
import Testing
import TrimlyMediaKit

struct MediaTrackSnapshotTests {
    @Test func distinguishesAbsentFailedAndSkipped() async throws {
        let empty = AVMutableComposition()
        let missing = AVURLAsset(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let requests = Mutex<[MediaTrackReader.Request]>([])
        try await MediaTrackReader.$onRequest.withValue({ request in requests.withLock { $0.append(request) } }) {
            let skipped = await MediaTrackReader.tracks(in: empty, mediaType: .video, selection: .none, fields: [.formats])
            let absent = await MediaTrackReader.tracks(in: empty, mediaType: .video, selection: .first, fields: [.formats])
            let failed = await MediaTrackReader.tracks(in: missing, mediaType: .audio, selection: .all, fields: [])
            #expect(skipped == .notRequested)
            #expect(absent == .value([]))
            #expect(failed == .failed)
            #expect(requests.withLock { $0 } == [.tracks(.video), .tracks(.audio)])
            let audio = try #require(empty.addMutableTrack(withMediaType: .audio, preferredTrackID: 1))
            audio.isEnabled = false
            _ = try #require(empty.addMutableTrack(withMediaType: .audio, preferredTrackID: 2))
            let first = await MediaTrackReader.tracks(
                in: empty, mediaType: .audio, selection: .first,
                fields: [.formats, .isEnabled, .estimatedDataRate, .timeRange]
            )
            let snapshot = try #require(first.loaded?.first)
            #expect(first.loaded?.count == 1)
            #expect(snapshot.trackID == 1 && snapshot.mediaType == .audio)
            #expect(snapshot.isEnabled == .value(false))
            #expect(snapshot.formats == .value([]))
            #expect(snapshot.estimatedDataRate == .undeclared)
            #expect(snapshot.languageCode == .notRequested)
            #expect(snapshot.timeRange.loaded != nil)
            #expect(requests.withLock { $0.count } == 7)
            let properties = try await MediaTrackReader.audioProperties(of: audio) { _ in true }
            #expect(!properties.isEnabled && !properties.matches && properties.formats.isEmpty)
            let associations = try await MediaTrackReader.associationReads(of: audio, types: [.audioFallback])
            #expect(associations[.audioFallback] == .undeclared)
            #expect(associations[.metadataReferent] == nil)
            let all = await MediaTrackReader.tracks(in: empty, mediaType: .audio, selection: .all, fields: [])
            #expect(all.loaded?.map(\.trackID) == [1, 2])
            #expect(requests.withLock { $0.count } == 8)
        }
    }

    @Test func binaryCameraIdentity() {
        func id(_ bytes: [UInt8]) -> Data? {
            CameraMetadata.GoProIdentifier(payload: Data(bytes)).matchingBytes
        }
        let binary: [UInt8] = Array(1...10) + [0, 11, 12, 13, 14, 15]
        #expect(id(binary) == Data(binary))
        #expect(CameraBody(goProCameraID: Data(binary)) != nil)
        #expect(CameraBody(goProCameraID: Data(binary + binary)) == nil)
        #expect(id(binary) != id(Array(binary.dropLast()) + [16]))
        #expect(id([0] + binary + [0]) == Data([0] + binary + [0]))
        #expect(id([65, 66, 67, 0, 0]) == Data([65, 66, 67]))
        #expect(id([0, 0]) == nil)
        #expect(id([]) == nil)
    }
}
