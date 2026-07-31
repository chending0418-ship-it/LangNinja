import Foundation
import Testing
@testable import LangNinja

struct VideoTranslationTests {
    @Test
    func firstReleaseLimitsAcceptThreeMinutesAndFiveHundredMegabytes() throws {
        let limits = VideoInputLimits.firstRelease

        try limits.validate(
            duration: 180,
            fileSize: 500 * 1_024 * 1_024
        )
    }

    @Test
    func firstReleaseLimitsRejectLongOrOversizedVideos() {
        let limits = VideoInputLimits.firstRelease

        #expect(throws: VideoInputError.durationExceeded(180)) {
            try limits.validate(duration: 180.01, fileSize: 1_024)
        }
        #expect(throws: VideoInputError.fileSizeExceeded(500 * 1_024 * 1_024)) {
            try limits.validate(
                duration: 20,
                fileSize: 500 * 1_024 * 1_024 + 1
            )
        }
    }

    @Test
    func mergesNearbyTranscriptResultsButKeepsLongGapsSeparate() {
        let input = [
            VideoTranscriptSegment(startTime: 0, endTime: 2, text: "Good"),
            VideoTranscriptSegment(startTime: 2.4, endTime: 4, text: "morning"),
            VideoTranscriptSegment(startTime: 7, endTime: 9, text: "こんにちは"),
            VideoTranscriptSegment(startTime: 9.3, endTime: 11, text: "世界")
        ]

        let output = VideoTranscriptSegmenter.merge(input)

        #expect(output.count == 2)
        #expect(output[0].text == "Good morning")
        #expect(output[0].startTime == 0)
        #expect(output[0].endTime == 4)
        #expect(output[1].text == "こんにちは世界")
    }

    @Test
    func videoInputKindPersistsTimelineMetadata() {
        let segment = TranslationSegment(
            speaker: .other,
            sourceLanguageCode: "ja",
            targetLanguageCode: "zh-Hans",
            sourceText: "ストライク",
            translatedText: "好球",
            isDemoTranslation: false,
            inputKind: .videoAudio,
            mediaStartTimeSeconds: 61,
            mediaEndTimeSeconds: 64.8
        )

        #expect(segment.inputKind == .videoAudio)
        #expect(segment.mediaTimeRangeText == "01:01–01:04")
    }

    @Test
    func formatsVideoTimeAsMinutesAndSeconds() {
        #expect(VideoTimeFormatter.string(from: 0) == "00:00")
        #expect(VideoTimeFormatter.string(from: 179.9) == "02:59")
    }
}
