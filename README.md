# TrimlyMediaKit

A small Swift library for the facts a media file gives without being decoded, on
Apple platforms: how its container is built, which camera wrote it, how its video
is encoded for colour, how long one frame lasts, and one shared Core Image context
for the work that follows. It uses only system frameworks and makes no network
connections.

It is the base of [Trimly360Kit](https://github.com/zshbleaker/Trimly360Kit) and
[TrimlyLUTKit](https://github.com/zshbleaker/TrimlyLUTKit), and can be used alone.

## What is in it

| | |
|---|---|
| Camera markers | `CameraMetadata`, `HiLightTagDecoder` and `DJIHighlightDecoder` return raw timestamps in seconds. The caller chooses how to merge nearby presses. |
| Container identification | `MediaContentType.resolve(filename:head:openable:)` uses up to 512 bytes when the filename is inconclusive. |
| Track metadata | Pass `QuickTimeTrackMetadata.appending(_:toMoovBox:)` to `MP4Container.rewriteTail` to add keyed metadata to the first video track. Existing metadata is preserved. |
| Byte access | `MediaByteSource` (a length and a blocking read of a range), `LocalMediaByteSource`, `MediaDataSource` |
| Containers | `MP4Container`: the top-level boxes, the movie box at the tail, and a rewrite of that box in place |
| Cameras | `CameraBody` (maker and serial), the colour profiles of Insta360, DJI and GoPro, `DJIRecordingEdges` (where one DJI recording continues in the next file), `SensorWindow`, `CameraFileExtensions` |
| Colour | `VideoColorInfo`, `MediaDynamicRange`: how a video track encodes colour, read from its tags and its codec |
| Timing | `VideoTrackTiming`: the exact frame duration of a track |
| Rendering | `MediaRenderContext`: one `CIContext` per working space, format, output space and memory target |

## Formats and edits

A description belongs to the supplied asset, which can be a virtual movie.
The original container, a track's natural size and a format's encoded dimensions
are separate facts. `formats(of:)` preserves order and throws on a failed load.
Use `TrackFormat(description)` for a description already loaded. A missing
declared depth stays nil even when ProRes supplies an effective depth.
`knownLogTransfer` recognizes Apple Log and Apple Log 2. Unknown values remain
in `logTransferFunction`.

```swift
import AVFoundation
import TrimlyMediaKit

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
```

A cursor uses media time. Map its PTS back with `assetTime(forMediaTime:)`.
Point conversions allow decoder preroll. Only the range conversion clips to
the half-open edit window. Multiple presented edits, scaling or missing edits
return nil. `VideoTrackTiming.read(from:allowingSampleReads:)` lets metadata
queries skip the sample table.

## Selected track properties

```swift
import AVFoundation
import TrimlyMediaKit

func enabledAudio(_ asset: AVAsset) async -> [CMPersistentTrackID]? {
    let result = await MediaTrackReader.tracks(
        in: asset, mediaType: .audio, selection: .all, fields: [.isEnabled]
    )
    return result.loaded?.filter { $0.isEnabled == .value(true) }.map(\.trackID)
}
```

`TrackRead` distinguishes `.notRequested`, `.failed`, `.undeclared` and
`.value`. A successful search with no tracks gives `.value([])`. Use
`snapshot(of:fields:)` on an existing track. The snapshot preserves an
indefinite range and reads no samples. Its frame duration uses the requested
minimum and nominal rate. To allow sample inspection, pass the same snapshot
to `VideoTrackTiming.resolve`. The task-local `MediaTrackReader.$onRequest`
counts snapshot property loads and track searches, including cached requests.

`CameraMetadata.GoProIdentifier.matchingBytes` retains embedded zero bytes
and trims trailing zero padding only for printable ASCII identifiers.

## Installation

With SwiftPM, in `Package.swift`:

```swift
platforms: [.macOS(.v26), .iOS(.v26)],  // and .tvOS(.v26), .visionOS(.v26)
dependencies: [
    .package(url: "https://github.com/zshbleaker/TrimlyMediaKit", from: "1.4.1"),
],
targets: [
    .target(name: "MyTarget", dependencies: [.product(name: "TrimlyMediaKit", package: "TrimlyMediaKit")]),
]
```

In Xcode: File > Add Package Dependencies, enter
`https://github.com/zshbleaker/TrimlyMediaKit`, and add the `TrimlyMediaKit` product
to your target.

The product is a dynamic library. In an app with extensions, **link it everywhere and
embed it once**: add the product to every target that imports it, and let only the app
embed `TrimlyMediaKit.framework`. Libraries that depend on it, such as Trimly360Kit and
TrimlyLUTKit, link the same framework, so every type exists once.

## Test fixtures

From 1.1.0, add the product `TrimlyMediaKitTestSupport` to a test target to
build synthetic MP4, Insta360, GoPro and DJI containers in memory. For example,
`GoProStub.file(bitDepth: 10)` returns a `Data` value for a parser test. The
files contain no playable video. The product has no resources or dependencies
and the runtime library does not link it.

## Examples

The colour and the frame duration of a video track, without decoding a frame:

```swift
func describe(_ track: AVAssetTrack) async -> String {
    let color = await VideoColorInfo.load(from: track)
    let frame = await VideoTrackTiming.frameDuration(of: track)
    let rate = frame.map { 1 / $0.seconds } ?? 0
    return "\(color.isHDR ? "HDR" : "SDR"), \(color.isLog ? "log, " : "")\(rate) frames per second"
}
```

Which camera wrote a file, from the bytes of its container:

```swift
func recording(of url: URL) throws -> DJIRecordingEdges? {
    try DJIRecordingEdges.read(LocalMediaByteSource(url: url))
}
```

Replacing the movie box at the tail of a file, for example to add track metadata after
an export. Run it on a blocking queue with exclusive access to the file; a failed write
puts the original tail back where it can:

```swift
func addBox(to url: URL, changing movie: (Data) -> Data) throws {
    try MP4Container.rewriteTail(at: url) { moov in movie(moov) }
}
```

A byte source of your own, for a file that a server hands out in ranges. Every reader
in this package, and in Trimly360Kit, takes one:

```swift
struct RemoteSource: MediaByteSource {
    let length: Int64
    let fetch: @Sendable (Range<Int64>) throws -> Data

    func read(at offset: Int64, count: Int) throws -> Data {
        try fetch(offset..<(offset + Int64(count)))
    }
}
```

## Compatibility

Versions follow [Semantic Versioning](https://semver.org). Every release says in
its [changelog](CHANGELOG.md) what it does to what a host may have stored or cached:
what the same file gives now for the colour classification, the camera facts and the
frame duration. `VideoColorInfo` is `Codable`; its stored form does not change within
a major version.

## Symbols for Trimly360Kit

Some symbols are `@_spi(Trimly360Kit) public`: the box walker, the sample table, the
Insta360 trailer reader and the like. Trimly360Kit uses them across package boundaries.
Keep these symbols and the shared test fixtures source-compatible within a major
version of TrimlyMediaKit. Other clients use the public API.

## Used in Trimly

[Trimly](https://apps.apple.com/app/id6773276396) uses this library throughout,
and the library continues to change with that app.

## Licence

MIT, see [LICENSE](LICENSE). Parts follow the work of other projects, see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
