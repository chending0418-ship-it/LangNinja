import AVFAudio
import AVFoundation
import CoreTransferable
import Foundation
import Speech
import UniformTypeIdentifiers

struct VideoInputLimits: Sendable, Equatable {
    static let firstRelease = VideoInputLimits(
        maximumDuration: 3 * 60,
        maximumFileSize: 500 * 1_024 * 1_024
    )

    let maximumDuration: TimeInterval
    let maximumFileSize: Int64

    func validate(duration: TimeInterval, fileSize: Int64) throws {
        guard duration.isFinite, duration > 0 else {
            throw VideoInputError.invalidDuration
        }
        guard duration <= maximumDuration else {
            throw VideoInputError.durationExceeded(maximumDuration)
        }
        guard fileSize > 0 else {
            throw VideoInputError.cannotReadFile
        }
        guard fileSize <= maximumFileSize else {
            throw VideoInputError.fileSizeExceeded(maximumFileSize)
        }
    }
}

struct PickedVideo: Transferable, Sendable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            PickedVideo(
                url: try VideoTemporaryFiles.copyIntoWorkspace(received.file)
            )
        }
    }
}

struct PreparedVideo: Identifiable, Sendable {
    let id: UUID
    let url: URL
    let duration: TimeInterval
    let fileSize: Int64

    init(
        id: UUID = UUID(),
        url: URL,
        duration: TimeInterval,
        fileSize: Int64
    ) {
        self.id = id
        self.url = url
        self.duration = duration
        self.fileSize = fileSize
    }

    var durationText: String {
        VideoTimeFormatter.string(from: duration)
    }

    var fileSizeText: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}

struct VideoTranscriptSegment: Identifiable, Equatable, Sendable {
    let id: UUID
    var startTime: TimeInterval
    var endTime: TimeInterval
    var text: String

    init(
        id: UUID = UUID(),
        startTime: TimeInterval,
        endTime: TimeInterval,
        text: String
    ) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
    }

    var timeRangeText: String {
        "\(VideoTimeFormatter.string(from: startTime)) – \(VideoTimeFormatter.string(from: endTime))"
    }
}

enum VideoProcessingStage: String, Sendable {
    case inspecting
    case extractingAudio
    case transcribing
    case completed

    var displayName: String {
        switch self {
        case .inspecting: "正在读取视频"
        case .extractingAudio: "正在提取音频"
        case .transcribing: "正在识别语音"
        case .completed: "语音识别完成"
        }
    }
}

struct VideoProcessingProgress: Equatable, Sendable {
    let stage: VideoProcessingStage
    let fractionCompleted: Double?

    init(stage: VideoProcessingStage, fractionCompleted: Double? = nil) {
        self.stage = stage
        if let fractionCompleted, fractionCompleted.isFinite {
            self.fractionCompleted = min(max(fractionCompleted, 0), 1)
        } else {
            self.fractionCompleted = nil
        }
    }
}

protocol VideoTranscriptionService: Sendable {
    func prepareVideo(at url: URL) async throws -> PreparedVideo

    func transcribe(
        _ video: PreparedVideo,
        language: AppLanguage,
        contextualStrings: [String],
        progress: @escaping @MainActor @Sendable (VideoProcessingProgress) -> Void
    ) async throws -> [VideoTranscriptSegment]

    func removeTemporaryVideo(_ video: PreparedVideo)
}

struct NativeVideoTranscriptionService: VideoTranscriptionService {
    let limits: VideoInputLimits

    init(limits: VideoInputLimits = .firstRelease) {
        self.limits = limits
        VideoTemporaryFiles.removeStaleFiles()
    }

    func prepareVideo(at url: URL) async throws -> PreparedVideo {
        try Task.checkCancellation()

        let ownedURL: URL
        if VideoTemporaryFiles.isInsideWorkspace(url) {
            ownedURL = url
        } else {
            ownedURL = try VideoTemporaryFiles.copyIntoWorkspace(url)
        }

        do {
            let fileSize = try VideoTemporaryFiles.fileSize(of: ownedURL)
            let asset = AVURLAsset(url: ownedURL)
            let durationValue = try await asset.load(.duration)
            let duration = durationValue.seconds
            try limits.validate(duration: duration, fileSize: fileSize)

            let isPlayable = try await asset.load(.isPlayable)
            guard isPlayable else {
                throw VideoInputError.unsupportedVideo
            }

            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            guard !videoTracks.isEmpty else {
                throw VideoInputError.noVideoTrack
            }

            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            guard !audioTracks.isEmpty else {
                throw VideoInputError.noAudioTrack
            }

            try Task.checkCancellation()
            return PreparedVideo(
                url: ownedURL,
                duration: duration,
                fileSize: fileSize
            )
        } catch {
            VideoTemporaryFiles.removeIfOwned(ownedURL)
            throw error
        }
    }

    func transcribe(
        _ video: PreparedVideo,
        language: AppLanguage,
        contextualStrings: [String],
        progress: @escaping @MainActor @Sendable (VideoProcessingProgress) -> Void
    ) async throws -> [VideoTranscriptSegment] {
        await progress(VideoProcessingProgress(stage: .inspecting))
        try Task.checkCancellation()

        guard SpeechTranscriber.isAvailable else {
            throw VideoInputError.speechRecognitionUnavailable
        }

        let requestedLocale = Locale(identifier: language.localeIdentifier)
        guard let locale = await SpeechTranscriber.supportedLocale(
            equivalentTo: requestedLocale
        ) else {
            throw VideoInputError.unsupportedLanguage(language.name)
        }

        let transcriber = SpeechTranscriber(
            locale: locale,
            preset: .timeIndexedProgressiveTranscription
        )
        let assetStatus = await AssetInventory.status(forModules: [transcriber])
        let installedIdentifiers = await SpeechTranscriber.installedLocales.map {
            $0.identifier(.bcp47)
        }
        guard assetStatus == .installed,
              installedIdentifiers.contains(locale.identifier(.bcp47)) else {
            throw VideoInputError.modelNotPrepared(language.name)
        }

        let audioURL = VideoTemporaryFiles.newAudioURL()
        defer {
            try? FileManager.default.removeItem(at: audioURL)
        }

        try await extractAudio(
            from: video.url,
            to: audioURL,
            progress: progress
        )
        try Task.checkCancellation()

        await progress(
            VideoProcessingProgress(stage: .transcribing, fractionCompleted: 0)
        )

        let context = AnalysisContext()
        context.contextualStrings[.general] = Array(contextualStrings.prefix(80))
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.setContext(context)
        let audioFile = try AVAudioFile(forReading: audioURL)

        let resultTask = Task {
            var finalizedResults: [VideoTranscriptSegment] = []
            for try await result in transcriber.results {
                try Task.checkCancellation()
                guard result.isFinal else { continue }

                let text = String(result.text.characters)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }

                let start = max(result.range.start.seconds, 0)
                let end = min(
                    max(result.range.end.seconds, start),
                    video.duration
                )
                finalizedResults.append(
                    VideoTranscriptSegment(
                        startTime: start,
                        endTime: end,
                        text: text
                    )
                )
                await progress(
                    VideoProcessingProgress(
                        stage: .transcribing,
                        fractionCompleted: video.duration > 0 ? end / video.duration : nil
                    )
                )
            }
            return finalizedResults
        }

        do {
            try await analyzer.start(inputAudioFile: audioFile, finishAfterFile: true)
            let rawSegments = try await resultTask.value
            try Task.checkCancellation()

            let segments = VideoTranscriptSegmenter.merge(rawSegments)
            guard !segments.isEmpty else {
                throw VideoInputError.noSpeechDetected
            }

            await progress(
                VideoProcessingProgress(stage: .completed, fractionCompleted: 1)
            )
            return segments
        } catch {
            resultTask.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    func removeTemporaryVideo(_ video: PreparedVideo) {
        VideoTemporaryFiles.removeIfOwned(video.url)
    }

    private func extractAudio(
        from videoURL: URL,
        to audioURL: URL,
        progress: @escaping @MainActor @Sendable (VideoProcessingProgress) -> Void
    ) async throws {
        await progress(
            VideoProcessingProgress(stage: .extractingAudio, fractionCompleted: 0)
        )

        let asset = AVURLAsset(url: videoURL)
        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetAppleM4A
        ), exportSession.supportedFileTypes.contains(.m4a) else {
            throw VideoInputError.cannotExtractAudio
        }

        let exportBox = VideoExportSessionBox(exportSession)
        let progressTask = Task {
            for await state in exportBox.session.states(updateInterval: 0.15) {
                guard !Task.isCancelled else { return }
                if case let .exporting(exportProgress) = state {
                    await progress(
                        VideoProcessingProgress(
                            stage: .extractingAudio,
                            fractionCompleted: exportProgress.fractionCompleted
                        )
                    )
                }
            }
        }

        defer { progressTask.cancel() }
        do {
            try await exportBox.session.export(to: audioURL, as: .m4a)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw VideoInputError.audioExtractionFailed(error.localizedDescription)
        }
    }
}

private final class VideoExportSessionBox: @unchecked Sendable {
    let session: AVAssetExportSession

    init(_ session: AVAssetExportSession) {
        self.session = session
    }
}

enum VideoTranscriptSegmenter {
    static func merge(
        _ input: [VideoTranscriptSegment],
        maximumDuration: TimeInterval = 18,
        maximumGap: TimeInterval = 1.2,
        maximumCharacters: Int = 180
    ) -> [VideoTranscriptSegment] {
        let ordered = input
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { lhs, rhs in
                if lhs.startTime == rhs.startTime {
                    return lhs.endTime < rhs.endTime
                }
                return lhs.startTime < rhs.startTime
            }

        guard var current = ordered.first else { return [] }
        var merged: [VideoTranscriptSegment] = []

        for next in ordered.dropFirst() {
            let gap = max(next.startTime - current.endTime, 0)
            let combinedDuration = max(next.endTime - current.startTime, 0)
            let combinedText = joined(current.text, next.text)
            let shouldMerge = gap <= maximumGap
                && combinedDuration <= maximumDuration
                && combinedText.count <= maximumCharacters

            if shouldMerge {
                current.endTime = max(current.endTime, next.endTime)
                current.text = combinedText
            } else {
                merged.append(current)
                current = next
            }
        }

        merged.append(current)
        return merged
    }

    private static func joined(_ lhs: String, _ rhs: String) -> String {
        let left = lhs.trimmingCharacters(in: .whitespacesAndNewlines)
        let right = rhs.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let leftCharacter = left.last,
              let rightCharacter = right.first else {
            return left + right
        }

        let needsSpace = leftCharacter.isASCII && rightCharacter.isASCII
            && !leftCharacter.isWhitespace && !rightCharacter.isWhitespace
            && !leftCharacter.isPunctuation && !rightCharacter.isPunctuation
        return needsSpace ? "\(left) \(right)" : left + right
    }
}

enum VideoTimeFormatter {
    static func string(from seconds: TimeInterval) -> String {
        let value = max(Int(seconds.rounded(.down)), 0)
        let minutes = value / 60
        let remainingSeconds = value % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }
}

enum VideoTemporaryFiles {
    private static let directoryName = "LangNinjaVideoWork"

    static func copyIntoWorkspace(_ sourceURL: URL) throws -> URL {
        let directory = try workspaceDirectory()
        let sourceSize = try? fileSize(of: sourceURL)
        if let sourceSize {
            try ensureCapacity(requiredBytes: sourceSize + 50 * 1_024 * 1_024)
        }
        let fileExtension = sourceURL.pathExtension.isEmpty
            ? "mov"
            : sourceURL.pathExtension
        let destinationURL = directory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(fileExtension)

        do {
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            return destinationURL
        } catch {
            throw VideoInputError.cannotLoadSelection
        }
    }

    static func newAudioURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LangNinjaAudio-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
    }

    static func fileSize(of url: URL) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard let fileSize = values.fileSize else {
            throw VideoInputError.cannotReadFile
        }
        return Int64(fileSize)
    }

    static func isInsideWorkspace(_ url: URL) -> Bool {
        guard let directory = try? workspaceDirectory() else { return false }
        return url.standardizedFileURL.path.hasPrefix(directory.standardizedFileURL.path + "/")
    }

    static func removeIfOwned(_ url: URL) {
        guard isInsideWorkspace(url) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func removeStaleFiles(olderThan age: TimeInterval = 24 * 60 * 60) {
        guard let directory = try? workspaceDirectory(),
              let files = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
              ) else {
            return
        }

        let cutoff = Date().addingTimeInterval(-age)
        for file in files {
            let modifiedAt = try? file.resourceValues(
                forKeys: [.contentModificationDateKey]
            ).contentModificationDate
            if modifiedAt.map({ $0 < cutoff }) ?? true {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private static func ensureCapacity(requiredBytes: Int64) throws {
        let values = try FileManager.default.temporaryDirectory.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        )
        if let available = values.volumeAvailableCapacityForImportantUsage,
           available < requiredBytes {
            throw VideoInputError.insufficientStorage
        }
    }

    private static func workspaceDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(directoryName, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        return directory
    }
}

enum VideoInputError: LocalizedError, Equatable {
    case cannotLoadSelection
    case cannotReadFile
    case insufficientStorage
    case invalidDuration
    case durationExceeded(TimeInterval)
    case fileSizeExceeded(Int64)
    case unsupportedVideo
    case noVideoTrack
    case noAudioTrack
    case cannotExtractAudio
    case audioExtractionFailed(String)
    case speechRecognitionUnavailable
    case unsupportedLanguage(String)
    case modelNotPrepared(String)
    case noSpeechDetected
    case cameraUnavailable
    case cameraPermissionDenied
    case microphonePermissionDenied

    var errorDescription: String? {
        switch self {
        case .cannotLoadSelection:
            "无法读取所选视频。请确认视频已从 iCloud 下载完成后重试。"
        case .cannotReadFile:
            "无法读取视频文件信息，请重新选择。"
        case .insufficientStorage:
            "设备可用空间不足，无法安全处理这个视频。请释放一些存储空间后重试。"
        case .invalidDuration:
            "视频时长无效，请重新选择。"
        case let .durationExceeded(maximum):
            "首版最多处理 \(Int(maximum / 60)) 分钟的视频，请先在“照片”中裁剪后重试。"
        case let .fileSizeExceeded(maximum):
            "视频超过 \(ByteCountFormatter.string(fromByteCount: maximum, countStyle: .file))，请压缩或裁剪后重试。"
        case .unsupportedVideo:
            "当前视频格式无法读取，请换一个视频重试。"
        case .noVideoTrack:
            "所选文件不包含视频画面，请选择照片 App 中的视频。"
        case .noAudioTrack:
            "这个视频没有可识别的音轨。"
        case .cannotExtractAudio:
            "当前视频的音频格式暂不支持。"
        case let .audioExtractionFailed(reason):
            "提取视频音频失败：\(reason)"
        case .speechRecognitionUnavailable:
            "当前设备暂时无法使用端侧语音识别。"
        case let .unsupportedLanguage(language):
            "这台设备暂不支持\(language)视频语音识别。"
        case let .modelNotPrepared(language):
            "请先在“设置 → 语音模型”下载并准备好\(language)模型。"
        case .noSpeechDetected:
            "没有在视频中识别到清晰语音。请检查输入语言或换一个视频。"
        case .cameraUnavailable:
            "当前设备没有可用相机。请改为选择已有视频。"
        case .cameraPermissionDenied:
            "请在系统设置中允许 LangNinja 使用相机。"
        case .microphonePermissionDenied:
            "录制有声音的视频需要麦克风权限，请在系统设置中允许 LangNinja 使用麦克风。"
        }
    }
}
