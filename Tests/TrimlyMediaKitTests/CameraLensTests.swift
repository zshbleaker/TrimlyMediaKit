import Foundation
import AVFoundation
import CoreGraphics
import Testing
import TrimlyMediaKit

struct CameraLensTests {
    @Test func firstValidValues() async {
        func item(_ key: String, _ value: String) -> AVMetadataItem {
            let item = AVMutableMetadataItem()
            item.keySpace = .quickTimeMetadata
            item.key = "com.apple.quicktime.camera.\(key)" as NSString
            item.value = value as NSString
            return item
        }
        let items = ["NaN", "inf", "-1", "0", "120", "35"].map {
            item("focal_length.35mm_equivalent", $0)
        } + ["F0", "FNaN", "-4", "F1.8", "2"].map { item("lens_irisfnumber", $0) }
        let lens = await CameraMetadata.lens(in: items + [item("lens_model", "Back 6.765mm f/1.8")])
        #expect(lens.focalLength35mm == 120)
        #expect(lens.fNumber == 1.8)
        #expect(lens.model == "Back 6.765mm f/1.8")
        #expect(lens.focalLength == 6.765)
        let invalid = await CameraMetadata.lens(in: [item("lens_model", "-1mm"), item("lens_irisfnumber", "F0")])
        #expect(invalid.focalLength == nil && invalid.fNumber == nil)
    }

    @Test func stillTransfers() {
        for name in [CGColorSpace.itur_2100_HLG, CGColorSpace.itur_2100_PQ] {
            let space = CGColorSpace(name: name)
            let info = VideoColorInfo(stillColorSpace: space)
            #expect(info.isHDR && !info.rangeIsInferred)
            #expect(info.bitsPerComponent == nil && info.yCbCrMatrix == nil)
            #expect(VideoColorInfo(colorSpace: space).rangeIsInferred)
        }
    }
}
