import Foundation
import Testing
import TrimlyMediaKit
import TrimlyMediaKitTestSupport

struct CameraFixtureTests {
    @Test func syntheticMoviesHaveMovieBoxes() throws {
        for data in [GoProStub.file(bitDepth: 10), DJIOSVStub.osvFile(),
                     Insta360Stub.x3Video(), Insta360Stub.x5Video()] {
            let boxes = try MP4Container.topLevelBoxes(MediaDataSource(data))
            #expect(boxes.contains { $0.type == "moov" })
        }
    }
}
