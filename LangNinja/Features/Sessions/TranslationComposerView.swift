import AVFoundation
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

struct TranslationComposerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppServices.self) private var services

    let session: TranslationSession
    @Binding var speaker: TranslationSpeaker

    @State private var sourceText = ""
    @State private var isTranslating = false
    @State private var errorTitle = "翻译失败"
    @State private var errorMessage: String?
    @State private var helperText: String?
    @State private var speechRecognizer = SpeechRecognitionService()
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var videoPickerItem: PhotosPickerItem?
    @State private var preparedPhoto: PreparedPhoto?
    @State private var preparedVideo: PreparedVideo?
    @State private var isShowingMediaOptions = false
    @State private var isShowingPhotosPicker = false
    @State private var isShowingVideosPicker = false
    @State private var isShowingCamera = false
    @State private var isShowingVideoCamera = false
    @State private var isPreparingPhoto = false
    @State private var isPreparingVideo = false
    @State private var offersSettingsShortcut = false
    @FocusState private var isTextFieldFocused: Bool

    private var sourceLanguage: AppLanguage {
        speaker == .me ? session.myLanguage : session.otherLanguage
    }

    private var targetLanguage: AppLanguage {
        speaker == .me ? session.otherLanguage : session.myLanguage
    }

    private var isBusy: Bool {
        isTranslating
            || speechRecognizer.isPreparing
            || isPreparingPhoto
            || isPreparingVideo
    }

    private var canSendText: Bool {
        !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isBusy
            && !speechRecognizer.isRecording
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("说话的人", selection: $speaker) {
                Text("我 · \(session.myLanguage.shortName)")
                    .tag(TranslationSpeaker.me)
                Text("对方 · \(session.otherLanguage.shortName)")
                    .tag(TranslationSpeaker.other)
            }
            .pickerStyle(.segmented)
            .disabled(isBusy || speechRecognizer.isRecording)
            .accessibilityHint("选择原文由谁说，以及对应的翻译方向")

            HStack(alignment: .bottom, spacing: 8) {
                TextField(
                    "输入\(sourceLanguage.name)",
                    text: $sourceText,
                    axis: .vertical
                )
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .focused($isTextFieldFocused)
                .submitLabel(.send)
                .disabled(isBusy || speechRecognizer.isRecording)
                .onSubmit {
                    guard canSendText else { return }
                    Task {
                        await translateAndSave(inputKind: .text)
                    }
                }

                Button {
                    isTextFieldFocused = false
                    isShowingMediaOptions = true
                } label: {
                    Image(systemName: "photo.stack.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor.opacity(0.12), in: .circle)
                }
                .buttonStyle(.plain)
                .disabled(isBusy || speechRecognizer.isRecording)
                .accessibilityLabel("媒体输入")
                .accessibilityHint("拍摄或选择照片和视频进行文字识别或语音翻译")

                Button {
                    Task {
                        await toggleVoiceInput()
                    }
                } label: {
                    Image(
                        systemName: speechRecognizer.isRecording
                            ? "stop.fill"
                            : "mic.fill"
                    )
                    .font(.body.weight(.semibold))
                    .foregroundStyle(
                        speechRecognizer.isRecording ? Color.white : Color.accentColor
                    )
                    .frame(width: 44, height: 44)
                    .background(
                        speechRecognizer.isRecording
                            ? Color.red
                            : Color.accentColor.opacity(0.12),
                        in: .circle
                    )
                    .symbolEffect(
                        .pulse,
                        options: .repeating,
                        isActive: speechRecognizer.isRecording
                    )
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel(
                    speechRecognizer.isRecording
                        ? "停止并翻译"
                        : "开始\(sourceLanguage.name)语音输入"
                )

                Button {
                    Task {
                        await translateAndSave(inputKind: .text)
                    }
                } label: {
                    Group {
                        if isTranslating {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.body.weight(.bold))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        canSendText ? Color.accentColor : Color.secondary.opacity(0.25),
                        in: .circle
                    )
                }
                .buttonStyle(.plain)
                .disabled(!canSendText)
                .accessibilityLabel("翻译并保存")
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 7)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: .rect(cornerRadius: 20)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color(uiColor: .separator).opacity(0.25), lineWidth: 0.5)
            }

            if let statusMessage {
                HStack(spacing: 6) {
                    if speechRecognizer.isPreparing
                        || isTranslating
                        || isPreparingPhoto
                        || isPreparingVideo
                    {
                        ProgressView()
                            .controlSize(.small)
                    } else if speechRecognizer.isRecording {
                        Image(systemName: "waveform")
                            .foregroundStyle(.red)
                            .symbolEffect(.variableColor.iterative)
                    }

                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(.bar)
        .confirmationDialog(
            "媒体输入",
            isPresented: $isShowingMediaOptions,
            titleVisibility: .visible
        ) {
            Button("拍照") {
                Task {
                    await requestCameraAccessAndPresent()
                }
            }
            Button("从照片中选择") {
                isShowingPhotosPicker = true
            }
            Button("录制视频") {
                Task {
                    await requestVideoCaptureAccessAndPresent()
                }
            }
            Button("选择视频") {
                isShowingVideosPicker = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("照片和视频只在设备端识别；确认后的文字才会发送给翻译服务。")
        }
        .photosPicker(
            isPresented: $isShowingPhotosPicker,
            selection: $photoPickerItem,
            matching: .images,
            preferredItemEncoding: .current
        )
        .onChange(of: photoPickerItem) {
            guard let item = photoPickerItem else { return }
            Task {
                await loadPhotoSelection(item)
            }
        }
        .photosPicker(
            isPresented: $isShowingVideosPicker,
            selection: $videoPickerItem,
            matching: .videos,
            preferredItemEncoding: .current
        )
        .onChange(of: videoPickerItem) {
            guard let item = videoPickerItem else { return }
            Task {
                await loadVideoSelection(item)
            }
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            SystemCameraPicker { imageData in
                isShowingCamera = false
                Task {
                    await preparePhoto(imageData)
                }
            } onCancel: {
                isShowingCamera = false
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $isShowingVideoCamera) {
            SystemVideoCameraPicker(
                maximumDuration: VideoInputLimits.firstRelease.maximumDuration
            ) { videoURL in
                isShowingVideoCamera = false
                Task {
                    await prepareVideo(videoURL)
                }
            } onCancel: {
                isShowingVideoCamera = false
            }
            .ignoresSafeArea()
        }
        .sheet(item: $preparedPhoto) { photo in
            PhotoTranslationReviewView(
                photo: photo,
                sourceLanguage: sourceLanguage,
                targetLanguage: targetLanguage,
                contextualStrings: session.domainTerminology,
                recognitionService: services.imageTextRecognitionService
            ) { text in
                try await performTranslation(
                    sourceText: text,
                    inputKind: .photo
                )
            }
        }
        .sheet(item: $preparedVideo) { video in
            VideoTranslationReviewView(
                video: video,
                sourceLanguage: sourceLanguage,
                targetLanguage: targetLanguage,
                contextualStrings: session.domainTerminology
            ) { transcriptSegment in
                try await performTranslation(
                    sourceText: transcriptSegment.text,
                    inputKind: .videoAudio,
                    mediaStartTimeSeconds: transcriptSegment.startTime,
                    mediaEndTimeSeconds: transcriptSegment.endTime
                )
            }
        }
        .onChange(of: speaker) {
            sourceText = ""
            helperText = nil
        }
        .onChange(of: speechRecognizer.transcript) {
            sourceText = speechRecognizer.transcript
        }
        .onChange(of: speechRecognizer.errorMessage) {
            guard let speechError = speechRecognizer.errorMessage else { return }
            errorTitle = "语音输入暂时不可用"
            errorMessage = speechError
            speechRecognizer.clearError()
        }
        .onDisappear {
            guard speechRecognizer.isRecording else { return }
            Task {
                await speechRecognizer.stop()
            }
        }
        .alert(
            errorTitle,
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            if offersSettingsShortcut {
                Button("打开设置") {
                    guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else {
                        return
                    }
                    UIApplication.shared.open(settingsURL)
                    errorMessage = nil
                }
            }
            Button("好", role: .cancel) {
                errorMessage = nil
                offersSettingsShortcut = false
            }
        } message: {
            Text(errorMessage ?? "未知错误")
        }
    }

    private var statusMessage: String? {
        if isTranslating {
            return "正在翻译为\(targetLanguage.name)…"
        }
        if isPreparingPhoto {
            return "正在载入并优化照片…"
        }
        if isPreparingVideo {
            return "正在获取并检查视频…"
        }
        if speechRecognizer.isPreparing || speechRecognizer.isRecording {
            return speechRecognizer.statusText
        }
        return helperText
    }

    private func toggleVoiceInput() async {
        isTextFieldFocused = false
        helperText = nil

        if speechRecognizer.isRecording {
            await speechRecognizer.stop()
            sourceText = speechRecognizer.transcript

            guard !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                helperText = speechRecognizer.statusText
                return
            }
            await translateAndSave(inputKind: .speech)
        } else {
            sourceText = ""
            await speechRecognizer.start(
                language: sourceLanguage,
                contextualStrings: session.domainTerminology,
                modelManager: services.speechModelManager
            )
        }
    }

    private func translateAndSave(inputKind: TranslationInputKind) async {
        let trimmedText = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty, !isTranslating else { return }

        isTextFieldFocused = false
        isTranslating = true
        helperText = nil
        defer { isTranslating = false }

        do {
            try await performTranslation(
                sourceText: trimmedText,
                inputKind: inputKind
            )
            sourceText = ""
        } catch {
            errorTitle = "翻译失败"
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    private func performTranslation(
        sourceText: String,
        inputKind: TranslationInputKind,
        mediaStartTimeSeconds: Double? = nil,
        mediaEndTimeSeconds: Double? = nil
    ) async throws -> String {
        let trimmedText = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return "" }

        let recentContext = session.segments
            .sorted(using: KeyPathComparator(\.createdAt))
            .suffix(6)
            .map { "\($0.sourceText) → \($0.translatedText)" }

        let request = TranslationRequest(
            sourceText: trimmedText,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            domainName: session.domainName,
            domainSummary: session.domainSummary,
            expertInstruction: session.domainExpertInstruction,
            terminology: session.domainTerminology,
            recentContext: recentContext,
            shouldSuggestSessionTitle: session.needsAutomaticTitle,
            sessionTitleLanguage: session.myLanguage
        )

        let response = try await services.translationService.translate(request)
        let segment = TranslationSegment(
            speaker: speaker,
            sourceLanguageCode: sourceLanguage.code,
            targetLanguageCode: targetLanguage.code,
            sourceText: trimmedText,
            translatedText: response.translatedText,
            isDemoTranslation: response.isDemo,
            inputKind: inputKind,
            mediaStartTimeSeconds: mediaStartTimeSeconds,
            mediaEndTimeSeconds: mediaEndTimeSeconds
        )
        modelContext.insert(segment)
        session.segments.append(segment)
        session.applyAutomaticTitle(response.suggestedSessionTitle)
        session.updatedAt = .now
        try modelContext.save()
        return response.translatedText
    }

    private func loadPhotoSelection(_ item: PhotosPickerItem) async {
        isTextFieldFocused = false
        helperText = nil
        offersSettingsShortcut = false

        do {
            guard let imageData = try await item.loadTransferable(type: Data.self) else {
                throw PhotoInputError.cannotLoadSelection
            }
            try Task.checkCancellation()
            await preparePhoto(imageData)
        } catch is CancellationError {
            return
        } catch {
            errorTitle = "无法载入照片"
            errorMessage = error.localizedDescription
        }

        photoPickerItem = nil
    }

    private func preparePhoto(_ imageData: Data) async {
        isPreparingPhoto = true
        helperText = nil
        offersSettingsShortcut = false
        defer { isPreparingPhoto = false }

        do {
            let photo = try await Task.detached(priority: .userInitiated) {
                try PhotoMediaPreparer.prepare(imageData: imageData)
            }.value
            try Task.checkCancellation()
            preparedPhoto = photo
        } catch is CancellationError {
            return
        } catch {
            errorTitle = "照片处理失败"
            errorMessage = error.localizedDescription
        }
    }

    private func loadVideoSelection(_ item: PhotosPickerItem) async {
        isTextFieldFocused = false
        helperText = nil
        offersSettingsShortcut = false
        isPreparingVideo = true
        defer {
            isPreparingVideo = false
            videoPickerItem = nil
        }

        do {
            guard let pickedVideo = try await item.loadTransferable(type: PickedVideo.self) else {
                throw VideoInputError.cannotLoadSelection
            }
            try Task.checkCancellation()
            preparedVideo = try await services.videoTranscriptionService.prepareVideo(
                at: pickedVideo.url
            )
        } catch is CancellationError {
            return
        } catch {
            errorTitle = "无法载入视频"
            errorMessage = error.localizedDescription
        }
    }

    private func prepareVideo(_ videoURL: URL) async {
        isPreparingVideo = true
        helperText = nil
        offersSettingsShortcut = false
        defer { isPreparingVideo = false }

        do {
            preparedVideo = try await services.videoTranscriptionService.prepareVideo(
                at: videoURL
            )
        } catch is CancellationError {
            return
        } catch {
            errorTitle = "视频处理失败"
            errorMessage = error.localizedDescription
        }
    }

    private func requestCameraAccessAndPresent() async {
        isTextFieldFocused = false
        helperText = nil
        offersSettingsShortcut = false

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            presentCameraIfAvailable()
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if granted {
                presentCameraIfAvailable()
            } else {
                showCameraPermissionError()
            }
        case .denied, .restricted:
            showCameraPermissionError()
        @unknown default:
            showCameraPermissionError()
        }
    }

    private func requestVideoCaptureAccessAndPresent() async {
        isTextFieldFocused = false
        helperText = nil
        offersSettingsShortcut = false

        let cameraGranted: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraGranted = true
        case .notDetermined:
            cameraGranted = await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            cameraGranted = false
        @unknown default:
            cameraGranted = false
        }

        guard cameraGranted else {
            errorTitle = "无法使用相机"
            errorMessage = VideoInputError.cameraPermissionDenied.localizedDescription
            offersSettingsShortcut = true
            return
        }

        let microphoneGranted: Bool
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            microphoneGranted = true
        case .undetermined:
            microphoneGranted = await AVAudioApplication.requestRecordPermission()
        case .denied:
            microphoneGranted = false
        @unknown default:
            microphoneGranted = false
        }

        guard microphoneGranted else {
            errorTitle = "无法录制声音"
            errorMessage = VideoInputError.microphonePermissionDenied.localizedDescription
            offersSettingsShortcut = true
            return
        }

        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            errorTitle = "相机不可用"
            errorMessage = VideoInputError.cameraUnavailable.localizedDescription
            return
        }
        isShowingVideoCamera = true
    }

    private func presentCameraIfAvailable() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            errorTitle = "相机不可用"
            errorMessage = PhotoInputError.cameraUnavailable.localizedDescription
            return
        }
        isShowingCamera = true
    }

    private func showCameraPermissionError() {
        errorTitle = "无法使用相机"
        errorMessage = PhotoInputError.cameraPermissionDenied.localizedDescription
        offersSettingsShortcut = true
    }
}
