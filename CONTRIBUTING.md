# Contributing

## Layout

```text
Package.swift
Sources/TrimlyMediaKit/
  IO/          byte sources: a length and a blocking read of a range
  Formats/     MP4 access, camera bodies, colour profiles, recording boundaries
  Color/       how a video track encodes colour
  Timing/      the exact frame duration of a track
  Rendering/   shared Core Image contexts
  Probe/       camera file extensions and input errors
Tests/TrimlyMediaKitTests/
Tools/test.sh
```

## Testing

```sh
Tools/test.sh               # all tests, on this Mac
Tools/test.sh --asan        # under AddressSanitizer
Tools/test.sh --tsan        # under ThreadSanitizer
Tools/test.sh --platforms   # compile for iOS, tvOS and visionOS devices
```

A fix starts with a test that fails for the reason of the fault. Tests use Swift
Testing. Files for tests are made up in the test; do not commit footage from a real
camera, it carries serial numbers, times and often GPS positions.

## Rules that must not be lost

**Stored forms stay.** Callers keep `VideoColorInfo` in their own files and databases.
Do not rename its keys or change what a missing key means.

**What a host caches.** A release says, in three lines of its changelog entry, whether
the same file now gives another camera body or colour profile, another colour
classification or another frame duration. Write `unchanged`, or `changed` with the
cameras and files that are affected. Hosts decide from these lines whether to throw
their caches away.

**Reads are bounded.** A reader takes a byte source and asks only for what the format
needs. A damaged or hostile file must not make it read more, or allocate without limit.

**`@_spi(Trimly360Kit)`.** A symbol that Trimly360Kit needs and a caller does not is
`@_spi(Trimly360Kit) public`. Keep these declarations and the
`TrimlyMediaKitTestSupport` fixtures source-compatible within a major version.
Run the Trimly360Kit tests against the MediaKit checkout before releasing changes
to either surface. Other implementation details stay `package` or `internal`.

**Only system frameworks.** No package dependency.
