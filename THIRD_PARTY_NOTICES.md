# Third-party notices

TrimlyMediaKit is MIT licensed, see [`LICENSE`](LICENSE). Parts of it were ported from or follow the work of other
projects, whose licences ask that their notices travel with the code. The file headers name the source too. Paths
below are under `Sources/TrimlyMediaKit/`.

## raw360-formats

The synthetic file builders in `Sources/TrimlyMediaKitTestSupport/` follow
`test/fixtures/`, including the published Insta360 X3 and DJI Osmo 360 calibration values.

The upstream: https://github.com/freeKC/raw360-formats (Dart, by FreeKC). Ported from its `lib/src/`, `docs/` and
`test/`, function by function or rule by rule: `Formats/Insta360Trailer.swift` (the trailer and the calibration
strings), `Formats/ProtobufWireReader.swift` and the camera colour profiles in `Formats/ColorProfile/`.

```
MIT License

Copyright (c) 2026 FreeKC

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## GyroView

`Formats/Insta360Trailer.swift` and `Formats/ColorProfile/Insta360ColorProfile.swift`: the trailer fields of the newer
Insta360 cameras and the log colour mode of the X6 follow what GyroView measured and documented (`docs/FORMAT.md`,
`docs/adr/`) at https://github.com/bubo-squared/GyroView.

```
MIT License

Copyright (c) 2026 Bubo²

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Facts taken from other projects, without code

Field numbers, box layouts, key names and value lists were looked up in the following. No code of these projects is
in this repository.

- telemetry-parser (https://github.com/AdrianEddy/telemetry-parser, MIT or Apache-2.0): the protobuf field numbers of
  the Insta360 metadata, and the field names and colour mode values of DJI's records.
- insta360-rs (https://github.com/OpenSpeleo/insta360-rs, Apache-2.0): the indexed trailer and the fields of newer
  Insta360 cameras.
- gpmf-parser (https://github.com/gopro/gpmf-parser, Apache-2.0 or MIT): the documentation of GoPro's GPMF format
  and of its settings values.
- ExifTool (https://exiftool.org): where some cameras keep their serial number and colour mode.
