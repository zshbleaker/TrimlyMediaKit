# Changelog

All notable changes to this package are described here. It follows
[Semantic Versioning](https://semver.org).

## [1.4.1] - 2026-12-27

- Camera body, colour profile and recording boundaries: unchanged.
- Video colour classification and its stored form: unchanged.
- Frame duration: unchanged.

Adds opt-in track snapshots, explicit read states, task-local request
observation, grouped playback properties and per-association results.
Timing resolution can reuse the loaded minimum and nominal rate. The new
CAME matching accessor preserves embedded zeros. Existing accessors retain
their previous behaviour.

## [1.4.0] - 2026-12-27

- Camera body, colour profile and recording boundaries: unchanged.
- Video colour classification and its stored form: unchanged.
- Frame duration: unchanged.

Adds TrackTimeMapping for a single unit-rate edit, exact codec identities,
ordered audio and video format facts, declared depth, HDR payloads, typed
Log markings, timecode samples and independent track queries. CameraMetadata
now exposes shared recording hints, ordered metadata items and CAME bytes.
VideoTrackTiming.read can skip sample reads.

## [1.3.0] - 2026-12-27

Adds validated QuickTime lens readings, Insta360 thumbnail identification
and an explicit HDR transfer initializer for still images. Existing colour
classification, camera identity, recording boundaries and timing are unchanged.

## [1.2.0] - 2026-12-27

- Camera body, colour profile and recording boundaries: unchanged.
- Video colour classification and its stored form: unchanged.
- Frame duration: unchanged.

Adds camera identification and settings, GoPro HiLight and DJI marker readers,
QuickTime video track metadata writing and container identification by file header.
GoPro readers share one GPMF parser.

## [1.1.0] - 2026-12-25

What the same file gives now:

- Camera body, colour profile and recording boundaries: unchanged.
- Video colour classification and its stored form: unchanged.
- Frame duration: unchanged.

Adds `TrimlyMediaKitTestSupport` for synthetic MP4, Insta360, GoPro and DJI files.

## [1.0.1] - 2026-12-25

What the same file gives now:

- Camera body, colour profile and recording boundaries: unchanged.
- Video colour classification and its stored form: unchanged.
- Frame duration: unchanged.

### Changed

- The product is a dynamic library, so that an app embeds a framework named
  `TrimlyMediaKit.framework` once. With automatic linkage Xcode named it after a hash.

## [1.0.0] - 2026-12-25

The first version as a package of its own. Until then the code was the
`TrimlyMediaKit` product of Trimly360Kit 2.0.0, with the same sources and the same module name.

What the same file gives now:

- Camera body, colour profile and recording boundaries: unchanged from Trimly360Kit 2.0.0.
- Video colour classification and its stored form: unchanged.
- Frame duration: unchanged.

### Changed

- Symbols that Trimly360Kit used through `package` access are now
  `@_spi(Trimly360Kit) public`. They are not API.
