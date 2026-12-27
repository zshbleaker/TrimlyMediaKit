import AVFoundation
import Foundation
import Testing
import TrimlyMediaKit

// The code of README.md, line for line: if it stops compiling, the README is wrong.

func describe(_ track: AVAssetTrack) async -> String {
    let color = await VideoColorInfo.load(from: track)
    let frame = await VideoTrackTiming.frameDuration(of: track)
    let rate = frame.map { 1 / $0.seconds } ?? 0
    return "\(color.isHDR ? "HDR" : "SDR"), \(color.isLog ? "log, " : "")\(rate) frames per second"
}

func recording(of url: URL) throws -> DJIRecordingEdges? {
    try DJIRecordingEdges.read(LocalMediaByteSource(url: url))
}

func addBox(to url: URL, changing movie: (Data) -> Data) throws {
    try MP4Container.rewriteTail(at: url) { moov in movie(moov) }
}

struct RemoteSource: MediaByteSource {
    let length: Int64
    let fetch: @Sendable (Range<Int64>) throws -> Data

    func read(at offset: Int64, count: Int) throws -> Data {
        try fetch(offset..<(offset + Int64(count)))
    }
}

struct ReadmeExamplesTests {
    @Test func aRemoteSourceReadsARange() throws {
        let bytes = Data(0..<100)
        let source = RemoteSource(length: 100) { range in bytes[Int(range.lowerBound)..<Int(range.upperBound)] }
        #expect(try source.read(at: 10, count: 3) == Data([10, 11, 12]))
        #expect(try source.read([0..<2, 98..<100]) == [Data([0, 1]), Data([98, 99])])
    }

    @Test func aFileWithoutBoxesIsNotRecordedByDJI() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data([0, 0, 0, 8] + Array("free".utf8)).write(to: url)
        #expect(try recording(of: url) == nil)
    }
}

func inspect(_ track: AVAssetTrack, selection: CMTimeRange) async throws {
    let formats = try await MediaTrackReader.formats(of: track)
    for format in formats {
        if let video = format.video {
            print(video.codec.code, video.declaredBitsPerComponent as Any,
                  video.color.bitsPerComponent as Any)
        }
    }
    guard let edit = TrackTimeMapping(segments: try await track.load(.segments)),
          let window = edit.mediaRange(forAssetRange: selection) else { return }
    print(window.start.seconds, window.end.seconds)
}
