import AVFAudio
import Foundation
import Observation
import OSLog
import Speech

@MainActor
@Observable
final class SpeechRecognitionService {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "LangNinja",
        category: "SpeechRecognition"
    )

    private(set) var isPreparing = false
    private(set) var isRecording = false
    private(set) var transcript = ""
    private(set) var statusText = "点击麦克风开始说话"
    private(set) var errorMessage: String?

    @ObservationIgnored
    private let audioEngine = AVAudioEngine()
    @ObservationIgnored
    private var analyzer: SpeechAnalyzer?
    @ObservationIgnored
    private var transcriber: SpeechTranscriber?
    @ObservationIgnored
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    @ObservationIgnored
    private var resultTask: Task<Void, Never>?
    @ObservationIgnored
    private var hasAudioTap = false

    private var finalizedTranscript = ""
    private var volatileTranscript = ""

    func start(language: AppLanguage, contextualStrings: [String]) async {
        guard !isPreparing, !isRecording else { return }

        isPreparing = true
        errorMessage = nil
        transcript = ""
        finalizedTranscript = ""
        volatileTranscript = ""
        statusText = "正在请求麦克风权限…"

        do {
            guard await Self.requestMicrophonePermission() else {
                throw SpeechRecognitionError.microphonePermissionDenied
            }

            statusText = "正在准备\(language.name)语音模型…"

            guard SpeechTranscriber.isAvailable else {
                throw SpeechRecognitionError.speechRecognitionUnavailable
            }

            let requestedLocale = Locale(identifier: language.localeIdentifier)
            guard let supportedLocale = await SpeechTranscriber.supportedLocale(
                equivalentTo: requestedLocale
            ) else {
                throw SpeechRecognitionError.unsupportedLanguage(language.name)
            }

            let transcriber = SpeechTranscriber(
                locale: supportedLocale,
                preset: .progressiveTranscription
            )

            do {
                try await Self.prepareAssets(
                    for: supportedLocale,
                    transcriber: transcriber,
                    languageName: language.name
                ) { [weak self] status in
                    self?.statusText = status
                }
            } catch {
                Self.logger.error(
                    "Unable to prepare \(language.code, privacy: .public) speech assets: \(error.localizedDescription, privacy: .public)"
                )
                throw SpeechRecognitionError.assetPreparationFailed(language.name)
            }

            let analyzer = SpeechAnalyzer(modules: [transcriber])
            let context = AnalysisContext()
            context.contextualStrings[.general] = Array(contextualStrings.prefix(80))
            try await analyzer.setContext(context)

            guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
                compatibleWith: [transcriber]
            ) else {
                throw SpeechRecognitionError.audioFormatUnavailable
            }

            let (inputSequence, continuation) = AsyncStream.makeStream(
                of: AnalyzerInput.self,
                bufferingPolicy: .unbounded
            )

            self.transcriber = transcriber
            self.analyzer = analyzer
            self.inputContinuation = continuation
            observeResults(from: transcriber)

            try configureAudioSession()
            try await analyzer.start(inputSequence: inputSequence)
            try startAudioInput(
                analyzerFormat: analyzerFormat,
                continuation: continuation
            )

            isRecording = true
            isPreparing = false
            statusText = "正在听…点击停止"
        } catch {
            await resetAfterFailure()
            errorMessage = error.localizedDescription
            statusText = "无法开始语音输入"
        }
    }

    func stop() async {
        guard isRecording || inputContinuation != nil else { return }

        isRecording = false
        isPreparing = true
        statusText = "正在整理识别结果…"
        stopAudioInput()
        inputContinuation?.finish()

        do {
            try await analyzer?.finalizeAndFinishThroughEndOfInput()
            await resultTask?.value
        } catch {
            errorMessage = error.localizedDescription
        }

        clearAnalysisObjects()
        deactivateAudioSession()
        isPreparing = false
        statusText = transcript.isEmpty
            ? "没有识别到语音，请重试"
            : "识别完成，可编辑后翻译"
    }

    func clearError() {
        errorMessage = nil
    }

    private func observeResults(from transcriber: SpeechTranscriber) {
        resultTask = Task { @MainActor [weak self] in
            do {
                for try await result in transcriber.results {
                    guard let self else { return }
                    let text = String(result.text.characters)
                    if result.isFinal {
                        finalizedTranscript += text
                        volatileTranscript = ""
                    } else {
                        volatileTranscript = text
                    }
                    transcript = finalizedTranscript + volatileTranscript
                }
            } catch is CancellationError {
                return
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func startAudioInput(
        analyzerFormat: AVAudioFormat,
        continuation: AsyncStream<AnalyzerInput>.Continuation
    ) throws {
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw SpeechRecognitionError.audioFormatUnavailable
        }

        let converter = try SpeechAudioBufferConverter(
            inputFormat: inputFormat,
            outputFormat: analyzerFormat
        )

        inputNode.installTap(
            onBus: 0,
            bufferSize: 4_096,
            format: inputFormat
        ) { buffer, _ in
            guard let convertedBuffer = try? converter.convert(buffer) else { return }
            continuation.yield(AnalyzerInput(buffer: convertedBuffer))
        }
        hasAudioTap = true

        audioEngine.prepare()
        try audioEngine.start()
    }

    private func stopAudioInput() {
        audioEngine.stop()
        if hasAudioTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasAudioTap = false
        }
    }

    private func resetAfterFailure() async {
        stopAudioInput()
        inputContinuation?.finish()
        await analyzer?.cancelAndFinishNow()
        resultTask?.cancel()
        clearAnalysisObjects()
        deactivateAudioSession()
        isPreparing = false
        isRecording = false
    }

    private func clearAnalysisObjects() {
        inputContinuation = nil
        analyzer = nil
        transcriber = nil
        resultTask = nil
    }

    private func configureAudioSession() throws {
        #if os(iOS)
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(
            .record,
            mode: .spokenAudio,
            options: [.duckOthers]
        )
        try audioSession.setActive(true)
        #endif
    }

    private func deactivateAudioSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
        #endif
    }

    private nonisolated static func requestMicrophonePermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    private nonisolated static func prepareAssets(
        for locale: Locale,
        transcriber: SpeechTranscriber,
        languageName: String,
        statusUpdate: @MainActor @escaping (String) -> Void
    ) async throws {
        await statusUpdate("正在检查\(languageName)离线语音模型…")
        try await ensureAssetReservation(for: locale)

        if let installationRequest = try await AssetInventory.assetInstallationRequest(
            supporting: [transcriber]
        ) {
            await statusUpdate("首次使用，正在下载\(languageName)离线语音模型…")
            try await installationRequest.downloadAndInstall()
        }
    }

    private nonisolated static func ensureAssetReservation(
        for locale: Locale
    ) async throws {
        do {
            try await AssetInventory.reserve(locale: locale)
        } catch {
            let reservedLocales = await AssetInventory.reservedLocales
            guard reservedLocales.count >= AssetInventory.maximumReservedLocales,
                  let localeToRelease = reservedLocales.first
            else {
                throw error
            }

            guard await AssetInventory.release(reservedLocale: localeToRelease) else {
                throw error
            }
            try await AssetInventory.reserve(locale: locale)
        }
    }
}

private final class SpeechAudioBufferConverter: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let outputFormat: AVAudioFormat

    init(inputFormat: AVAudioFormat, outputFormat: AVAudioFormat) throws {
        guard let converter = AVAudioConverter(
            from: inputFormat,
            to: outputFormat
        ) else {
            throw SpeechRecognitionError.audioFormatUnavailable
        }
        self.converter = converter
        self.outputFormat = outputFormat
    }

    func convert(_ inputBuffer: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        let ratio = outputFormat.sampleRate / inputBuffer.format.sampleRate
        let frameCapacity = AVAudioFrameCount(
            max(1, ceil(Double(inputBuffer.frameLength) * ratio) + 1)
        )
        guard let outputBuffer = AVAudioPCMBuffer(
            pcmFormat: outputFormat,
            frameCapacity: frameCapacity
        ) else {
            throw SpeechRecognitionError.audioConversionFailed
        }

        var conversionError: NSError?
        let converterInput = SpeechAudioConverterInput(buffer: inputBuffer)
        let status = converter.convert(
            to: outputBuffer,
            error: &conversionError
        ) { _, inputStatus in
            converterInput.next(inputStatus: inputStatus)
        }

        if status == .error {
            throw conversionError ?? SpeechRecognitionError.audioConversionFailed
        }
        return outputBuffer
    }
}

private final class SpeechAudioConverterInput: @unchecked Sendable {
    private let buffer: AVAudioPCMBuffer
    private let lock = NSLock()
    private var didProvideInput = false

    init(buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func next(
        inputStatus: UnsafeMutablePointer<AVAudioConverterInputStatus>
    ) -> AVAudioBuffer? {
        lock.lock()
        defer { lock.unlock() }

        guard !didProvideInput else {
            inputStatus.pointee = .noDataNow
            return nil
        }

        didProvideInput = true
        inputStatus.pointee = .haveData
        return buffer
    }
}

private enum SpeechRecognitionError: LocalizedError {
    case microphonePermissionDenied
    case speechRecognitionUnavailable
    case unsupportedLanguage(String)
    case assetPreparationFailed(String)
    case audioFormatUnavailable
    case audioConversionFailed

    var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            "没有麦克风权限。请在系统设置中允许 LangNinja 使用麦克风。"
        case .speechRecognitionUnavailable:
            "当前设备暂时无法使用端侧语音识别，请使用文字输入或稍后重试。"
        case let .unsupportedLanguage(language):
            "这台设备暂不支持\(language)语音识别。"
        case let .assetPreparationFailed(language):
            "无法准备\(language)离线语音模型。请确认设备已联网且有足够存储空间，然后重试。"
        case .audioFormatUnavailable:
            "当前麦克风的音频格式不可用。"
        case .audioConversionFailed:
            "麦克风音频无法转换为语音识别格式。"
        }
    }
}
