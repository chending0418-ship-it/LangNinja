import AVFAudio
import Foundation
import Observation
import OSLog
import Speech

enum SpeechModelState: Equatable {
    case unknown
    case checking
    case notDownloaded
    case downloading(progress: Double?)
    case ready
    case unavailable(String)
    case failed(String)
}

@MainActor
@Observable
final class SpeechModelManager {
    private static let requestedLanguageCodesKey =
        "speechModelManager.requestedLanguageCodes.v1"
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "LangNinja",
        category: "SpeechModels"
    )

    private(set) var states: [String: SpeechModelState] = [:]

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private var requestedLanguageCodes: Set<String>
    @ObservationIgnored
    private var activeDownloads: [String: Task<Void, Never>] = [:]
    @ObservationIgnored
    private var didRestorePersistentModels = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        requestedLanguageCodes = Set(
            defaults.stringArray(
                forKey: Self.requestedLanguageCodesKey
            ) ?? []
        )
    }

    func state(for language: AppLanguage) -> SpeechModelState {
        states[language.code] ?? .unknown
    }

    func refreshAll() async {
        for language in AppLanguage.supported {
            _ = await refresh(language)
        }
    }

    @discardableResult
    func refresh(_ language: AppLanguage) async -> SpeechModelState {
        if activeDownloads[language.code] != nil {
            return state(for: language)
        }

        states[language.code] = .checking

        do {
            let preparation = try await Self.makePreparation(for: language)
            let isInstalled = await Self.isModelInstalled(
                for: preparation.locale
            )
            let status = await AssetInventory.status(
                forModules: [preparation.transcriber]
            )
            Self.logVerification(
                language: language,
                locale: preparation.locale,
                isInstalled: isInstalled,
                status: status
            )
            if isInstalled,
               requestedLanguageCodes.contains(language.code) {
                try await Self.ensureAssetReservation(for: preparation.locale)
            }

            let state = Self.state(
                for: status,
                isInstalled: isInstalled
            )
            states[language.code] = state
            return state
        } catch {
            let state = Self.state(for: error)
            states[language.code] = state
            return state
        }
    }

    /// Restores reservations and resumes downloads requested in an earlier launch.
    /// Apple owns the actual asset download; this manager owns the UI observation task.
    func restorePersistentModels() async {
        guard !didRestorePersistentModels else { return }
        didRestorePersistentModels = true

        for language in AppLanguage.supported
        where requestedLanguageCodes.contains(language.code) {
            let currentState = await refresh(language)
            switch currentState {
            case .notDownloaded, .downloading:
                download(language)
            default:
                break
            }
        }
    }

    /// Rechecks retained models when the app returns to the foreground.
    func resumePersistentDownloads() async {
        if !didRestorePersistentModels {
            await restorePersistentModels()
            return
        }

        for language in AppLanguage.supported
        where requestedLanguageCodes.contains(language.code) {
            guard activeDownloads[language.code] == nil else { continue }
            let currentState = await refresh(language)
            switch currentState {
            case .notDownloaded, .downloading:
                download(language)
            default:
                break
            }
        }
    }

    /// Starts a manager-owned task so changing tabs does not cancel progress tracking.
    func download(_ language: AppLanguage) {
        remember(language)
        guard activeDownloads[language.code] == nil else { return }

        let existingProgress: Double?
        if case let .downloading(progress) = state(for: language) {
            existingProgress = progress
        } else {
            existingProgress = nil
        }
        states[language.code] = .downloading(progress: existingProgress)

        activeDownloads[language.code] = Task { @MainActor [weak self] in
            await self?.performDownload(language)
        }
    }

    /// Confirms that an installed model is also reserved for this app.
    func prepareForUse(_ language: AppLanguage) async -> SpeechModelState {
        let currentState = await refresh(language)
        guard currentState == .ready else {
            return currentState
        }

        do {
            let preparation = try await Self.makePreparation(for: language)
            try await Self.ensureAssetReservation(for: preparation.locale)
            let isInstalled = await Self.isModelInstalled(
                for: preparation.locale
            )
            let status = await AssetInventory.status(
                forModules: [preparation.transcriber]
            )
            Self.logVerification(
                language: language,
                locale: preparation.locale,
                isInstalled: isInstalled,
                status: status
            )
            let verifiedState = Self.state(
                for: status,
                isInstalled: isInstalled
            )
            guard verifiedState == .ready else {
                states[language.code] = verifiedState
                return verifiedState
            }
            remember(language)
            return .ready
        } catch {
            let failureState = Self.state(for: error)
            states[language.code] = failureState
            return failureState
        }
    }

    private func performDownload(_ language: AppLanguage) async {
        defer {
            activeDownloads[language.code] = nil
        }

        do {
            let preparation = try await Self.makePreparation(for: language)
            try await Self.ensureAssetReservation(for: preparation.locale)

            let isInstalled = await Self.isModelInstalled(
                for: preparation.locale
            )
            let status = await AssetInventory.status(
                forModules: [preparation.transcriber]
            )
            Self.logVerification(
                language: language,
                locale: preparation.locale,
                isInstalled: isInstalled,
                status: status
            )
            if isInstalled, status == .installed {
                states[language.code] = .ready
                return
            }

            guard status != .unsupported else {
                states[language.code] = .unavailable(
                    "当前设备不支持\(language.name)"
                )
                return
            }

            guard let request = try await AssetInventory.assetInstallationRequest(
                supporting: [preparation.transcriber]
            ) else {
                await applyCurrentStatus(
                    for: preparation.transcriber,
                    locale: preparation.locale,
                    language: language
                )
                return
            }

            states[language.code] = .downloading(
                progress: Self.normalizedProgress(request.progress.fractionCompleted)
            )
            let progressTask = observeProgress(
                request.progress,
                language: language
            )

            do {
                try await request.downloadAndInstall()
            } catch {
                progressTask.cancel()
                let latestStatus = await AssetInventory.status(
                    forModules: [preparation.transcriber]
                )
                if latestStatus == .downloading {
                    await monitorInstallation(
                        transcriber: preparation.transcriber,
                        locale: preparation.locale,
                        progress: request.progress,
                        language: language
                    )
                } else {
                    states[language.code] = Self.state(for: error)
                }
                return
            }

            progressTask.cancel()
            await monitorInstallation(
                transcriber: preparation.transcriber,
                locale: preparation.locale,
                progress: request.progress,
                language: language
            )
        } catch {
            states[language.code] = Self.state(for: error)
        }
    }

    private func observeProgress(
        _ progress: Progress,
        language: AppLanguage
    ) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                states[language.code] = .downloading(
                    progress: Self.normalizedProgress(progress.fractionCompleted)
                )
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func monitorInstallation(
        transcriber: SpeechTranscriber,
        locale: Locale,
        progress: Progress,
        language: AppLanguage
    ) async {
        var installedStatusChecks = 0

        while !Task.isCancelled {
            let isInstalled = await Self.isModelInstalled(for: locale)
            let status = await AssetInventory.status(forModules: [transcriber])
            Self.logVerification(
                language: language,
                locale: locale,
                isInstalled: isInstalled,
                status: status
            )
            if isInstalled, status == .installed {
                states[language.code] = .ready
                return
            }

            switch status {
            case .installed:
                installedStatusChecks += 1
                guard installedStatusChecks < 15 else {
                    states[language.code] = .failed(
                        "iOS 显示安装已结束，但\(language.name)尚未出现在本机可用模型列表，请稍后重试"
                    )
                    return
                }
                states[language.code] = .downloading(progress: 1)
                try? await Task.sleep(for: .seconds(1))
            case .unsupported:
                states[language.code] = .unavailable(
                    "当前设备不支持\(language.name)"
                )
                return
            case .supported:
                states[language.code] = .notDownloaded
                return
            case .downloading:
                installedStatusChecks = 0
                states[language.code] = .downloading(
                    progress: Self.normalizedProgress(progress.fractionCompleted)
                )
                try? await Task.sleep(for: .seconds(1))
            @unknown default:
                states[language.code] = .failed("无法判断语音模型的下载状态")
                return
            }
        }
    }

    private func applyCurrentStatus(
        for transcriber: SpeechTranscriber,
        locale: Locale,
        language: AppLanguage
    ) async {
        let isInstalled = await Self.isModelInstalled(for: locale)
        let status = await AssetInventory.status(forModules: [transcriber])
        Self.logVerification(
            language: language,
            locale: locale,
            isInstalled: isInstalled,
            status: status
        )
        states[language.code] = Self.state(
            for: status,
            isInstalled: isInstalled
        )
    }

    private func remember(_ language: AppLanguage) {
        guard requestedLanguageCodes.insert(language.code).inserted else { return }
        defaults.set(
            requestedLanguageCodes.sorted(),
            forKey: Self.requestedLanguageCodesKey
        )
    }

    private nonisolated static func makePreparation(
        for language: AppLanguage
    ) async throws -> (locale: Locale, transcriber: SpeechTranscriber) {
        guard SpeechTranscriber.isAvailable else {
            throw SpeechModelPreparationError.deviceUnavailable
        }

        let requestedLocale = Locale(identifier: language.localeIdentifier)
        guard let locale = await SpeechTranscriber.supportedLocale(
            equivalentTo: requestedLocale
        ) else {
            throw SpeechModelPreparationError.unsupportedLanguage(language.name)
        }

        return (
            locale,
            SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        )
    }

    private nonisolated static func ensureAssetReservation(
        for locale: Locale
    ) async throws {
        do {
            try await AssetInventory.reserve(locale: locale)
        } catch {
            let reservedLocales = await AssetInventory.reservedLocales
            if reservedLocales.count >= AssetInventory.maximumReservedLocales {
                throw SpeechModelPreparationError.reservationLimit(
                    AssetInventory.maximumReservedLocales
                )
            }
            throw error
        }
    }

    private nonisolated static func isModelInstalled(
        for locale: Locale
    ) async -> Bool {
        let requestedIdentifier = locale.identifier(.bcp47)
        let installedLocales = await SpeechTranscriber.installedLocales
        return installedLocales.contains {
            $0.identifier(.bcp47) == requestedIdentifier
        }
    }

    private nonisolated static func state(
        for status: AssetInventory.Status,
        isInstalled: Bool
    ) -> SpeechModelState {
        if isInstalled, status == .installed {
            return .ready
        }

        return switch status {
        case .unsupported:
            .unavailable("当前设备不支持此语言的端侧语音识别")
        case .supported:
            .notDownloaded
        case .downloading:
            .downloading(progress: nil)
        case .installed:
            .failed("iOS 资源状态与本机模型清单不一致，请稍后下拉刷新")
        @unknown default:
            .failed("无法判断语音模型的下载状态")
        }
    }

    private static func logVerification(
        language: AppLanguage,
        locale: Locale,
        isInstalled: Bool,
        status: AssetInventory.Status
    ) {
        logger.info(
            """
            Model verification language=\(language.code, privacy: .public) \
            locale=\(locale.identifier(.bcp47), privacy: .public) \
            installedLocales=\(isInstalled, privacy: .public) \
            assetStatus=\(statusLabel(status), privacy: .public)
            """
        )
    }

    private static func statusLabel(
        _ status: AssetInventory.Status
    ) -> String {
        switch status {
        case .unsupported:
            "unsupported"
        case .supported:
            "supported"
        case .downloading:
            "downloading"
        case .installed:
            "installed"
        @unknown default:
            "unknown"
        }
    }

    private nonisolated static func normalizedProgress(
        _ value: Double
    ) -> Double? {
        guard value.isFinite else { return nil }
        return min(max(value, 0), 1)
    }

    private nonisolated static func state(for error: Error) -> SpeechModelState {
        if let preparationError = error as? SpeechModelPreparationError {
            switch preparationError {
            case .deviceUnavailable:
                return .unavailable("当前设备不支持端侧语音识别")
            case let .unsupportedLanguage(language):
                return .unavailable("当前设备不支持\(language)")
            case let .reservationLimit(maximum):
                return .failed(
                    "设备最多可保留 \(maximum) 种语音语言，请先在系统中释放不再使用的语言"
                )
            }
        }
        return .failed(error.localizedDescription)
    }
}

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

    func start(
        language: AppLanguage,
        contextualStrings: [String],
        modelManager: SpeechModelManager
    ) async {
        guard !isPreparing, !isRecording else { return }

        isPreparing = true
        errorMessage = nil
        transcript = ""
        finalizedTranscript = ""
        volatileTranscript = ""
        statusText = "正在检查\(language.name)语音模型…"

        do {
            let modelState = await modelManager.prepareForUse(language)
            switch modelState {
            case .ready:
                break
            case .unavailable:
                throw SpeechRecognitionError.speechRecognitionUnavailable
            case .notDownloaded:
                modelManager.download(language)
                throw SpeechRecognitionError.modelDownloading(language.name)
            case .downloading:
                modelManager.download(language)
                throw SpeechRecognitionError.modelDownloading(language.name)
            case .failed:
                throw SpeechRecognitionError.assetPreparationFailed(language.name)
            default:
                throw SpeechRecognitionError.modelNotPrepared(language.name)
            }

            statusText = "正在请求麦克风权限…"
            guard await Self.requestMicrophonePermission() else {
                throw SpeechRecognitionError.microphonePermissionDenied
            }
            Self.logger.info("Microphone permission accepted")

            statusText = "正在初始化\(language.name)语音识别…"
            let requestedLocale = Locale(identifier: language.localeIdentifier)
            guard let supportedLocale = await SpeechTranscriber.supportedLocale(
                equivalentTo: requestedLocale
            ) else {
                throw SpeechRecognitionError.unsupportedLanguage(language.name)
            }
            Self.logger.info(
                "Speech locale resolved locale=\(supportedLocale.identifier(.bcp47), privacy: .public)"
            )

            let transcriber = SpeechTranscriber(
                locale: supportedLocale,
                preset: .progressiveTranscription
            )

            let analyzer = SpeechAnalyzer(modules: [transcriber])
            let context = AnalysisContext()
            context.contextualStrings[.general] = Array(contextualStrings.prefix(80))
            try await analyzer.setContext(context)
            Self.logger.info("Speech analysis context configured")

            statusText = "正在准备麦克风音频…"
            guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
                compatibleWith: [transcriber]
            ) else {
                throw SpeechRecognitionError.audioFormatUnavailable
            }
            Self.logger.info(
                "Analyzer format sampleRate=\(analyzerFormat.sampleRate, privacy: .public) channels=\(analyzerFormat.channelCount, privacy: .public)"
            )

            let (inputSequence, continuation) = AsyncStream.makeStream(
                of: AnalyzerInput.self,
                bufferingPolicy: .unbounded
            )

            self.transcriber = transcriber
            self.analyzer = analyzer
            self.inputContinuation = continuation
            observeResults(from: transcriber)

            try configureAudioSession()
            Self.logger.info("Audio session activated")
            try await analyzer.start(inputSequence: inputSequence)
            Self.logger.info("Speech analyzer started")
            statusText = "正在启动麦克风…"
            try startAudioInput(
                analyzerFormat: analyzerFormat,
                continuation: continuation
            )
            Self.logger.info("Audio engine started")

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

        let tapHandler = Self.makeAudioTapHandler(
            converter: converter,
            continuation: continuation
        )
        inputNode.installTap(
            onBus: 0,
            bufferSize: 4_096,
            format: inputFormat,
            block: tapHandler
        )
        hasAudioTap = true

        audioEngine.prepare()
        try audioEngine.start()
    }

    /// AVAudioEngine invokes tap blocks on a realtime audio thread. Creating the
    /// block in this nonisolated function prevents Swift 6 from inheriting the
    /// service's MainActor isolation and trapping on the first audio buffer.
    private nonisolated static func makeAudioTapHandler(
        converter: SpeechAudioBufferConverter,
        continuation: AsyncStream<AnalyzerInput>.Continuation
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let convertedBuffer = try? converter.convert(buffer) else {
                return
            }
            continuation.yield(AnalyzerInput(buffer: convertedBuffer))
        }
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
            mode: .measurement,
            options: []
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

    private static func requestMicrophonePermission() async -> Bool {
        let currentPermission = AVAudioApplication.shared.recordPermission
        logger.info(
            "Microphone permission before request=\(permissionLabel(currentPermission), privacy: .public)"
        )

        switch currentPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            let granted = await AVAudioApplication.requestRecordPermission()
            logger.info(
                "Microphone permission request completed granted=\(granted, privacy: .public)"
            )
            return granted
        @unknown default:
            logger.error("Unknown microphone permission state")
            return false
        }
    }

    private static func permissionLabel(
        _ permission: AVAudioApplication.recordPermission
    ) -> String {
        switch permission {
        case .granted:
            "granted"
        case .denied:
            "denied"
        case .undetermined:
            "undetermined"
        @unknown default:
            "unknown"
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
    case modelDownloading(String)
    case modelNotPrepared(String)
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
        case let .modelDownloading(language):
            "语音输入暂时不可用，正在下载\(language)模型。下载完成后请再试。"
        case let .modelNotPrepared(language):
            "请先前往“设置 → 语音模型”下载\(language)模型。"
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

private enum SpeechModelPreparationError: Error {
    case deviceUnavailable
    case unsupportedLanguage(String)
    case reservationLimit(Int)
}
