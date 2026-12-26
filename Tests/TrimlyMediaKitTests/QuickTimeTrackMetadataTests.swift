import Foundation
import Testing
import TrimlyMediaKit
import TrimlyMediaKitTestSupport

struct QuickTimeTrackMetadataTests {
    @Test func appendOnce() throws {
        let handler = MP4Fixture.box("hdlr", Array(repeating: 0, count: 8) + Array("vide".utf8))
        let track = MP4Fixture.box("trak", MP4Fixture.box("mdia", handler))
        let movie = Data(MP4Fixture.box("moov", track))
        let item = QuickTimeTrackMetadata.Item(key: "example", type: 1, value: Data("value".utf8))
        let result = try #require(try QuickTimeTrackMetadata.appending([item], toMoovBox: movie))
        #expect(result.count > movie.count)
        #expect(try QuickTimeTrackMetadata.appending([item], toMoovBox: result) == nil)
        #expect(try QuickTimeTrackMetadata.appending([], toMoovBox: movie) == nil)
    }
}
