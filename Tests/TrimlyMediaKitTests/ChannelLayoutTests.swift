import AudioToolbox
import Testing
@testable import TrimlyMediaKit

struct ChannelLayoutTests {
    @Test func truncatedDescriptionsNeverReadPastLayout() {
        var layout = AudioChannelLayout()
        layout.mChannelLayoutTag = kAudioChannelLayoutTag_UseChannelDescriptions
        layout.mNumberChannelDescriptions = .max
        layout.mChannelDescriptions.mChannelLabel = kAudioChannelLabel_Left
        withUnsafeBytes(of: layout) { bytes in
            let (_, labels, data) = AudioFormatFacts.readLayout(bytes)
            #expect(labels == [kAudioChannelLabel_Left] && data == nil)
            #expect(AudioFormatFacts.readLayout(UnsafeRawBufferPointer(rebasing: bytes.prefix(3))).0 == nil)
        }
    }
}
