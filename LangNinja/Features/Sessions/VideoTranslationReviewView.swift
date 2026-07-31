import AVFoundation
import AVKit
import SwiftUI

struct VideoTranslationReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @Environment(\.scenePhase) private var scenePhase

    let video: PreparedVideo
    let sourceLanguage: AppLanguage
    let targetLanguage: AppLanguage
    let contextualStrings: [String]
    let onTranslate: @MainActor (VideoTranscriptSegment) async throws -> String

    @State private var player: AVPlayer
    @State private var segments: [VideoTranscriptSegment] = []
    @State private var selectedSegmentIDs = Set<UUID>()
    @State private var translatedTexts: [UUID: String] = [:]
    @State private var savedSegmentIDs = Set<UUID>()
    @State private var processingProgress = VideoProcessingProgress(stage: .inspecting)
    @State private var isTranscribing = true
    @State private var isTranslating = false
    @State private var translationCompletedCount = 0
    @State private var errorTitle = "视频处理失败"
    @State private var errorMessage: String?
    @State private var transcriptionTask: Task<Void, Never>?
    @State private var translationTask: Task<Void, Never>?

    init(
        video: PreparedVideo,
        sourceLanguage: AppLanguage,
        targetLanguage: AppLanguage,
        contextualStrings: [String],
        onTranslate: @escaping @MainActor (VideoTranscriptSegment) async throws -> String
    ) {
        self.video = video
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.contextualStrings = contextualStrings
        self.onTranslate = onTranslate
        _player = State(initialValue: AVPlayer(url: video.url))
    }

    private var selectedUnsavedSegments: [VideoTranscriptSegment] {
        segments.filter {
            selectedSegmentIDs.contains($0.id)
                && !savedSegmentIDs.contains($0.id)
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var canTranslate: Bool {
        !selectedUnsavedSegments.isEmpty && !isTranscribing && !isTranslating
    }

    private var activeSelectedSegmentIDs: Set<UUID> {
        Set(
            segments.lazy
                .filter {
                    selectedSegmentIDs.contains($0.id)
                        && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                .map(\.id)
        )
    }

    private var allSelectedSegmentsSaved: Bool {
        !activeSelectedSegmentIDs.isEmpty
            && activeSelectedSegmentIDs.isSubset(of: savedSegmentIDs)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    videoPreview
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                Section {
                    processingStatus
                }

                Section {
                    transcriptContent
                } header: {
                    HStack {
                        Text("视频语音")
                        Spacer()
                        if !segments.isEmpty {
                            Text("已选 \(selectedSegmentIDs.count)/\(segments.count)")
                                .textCase(nil)
                        }
                    }
                } footer: {
                    Text("视频和音频只在设备端处理；只有你确认的转写文字会发送给 v-pai 翻译。")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("\(sourceLanguage.shortName) → \(targetLanguage.shortName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isTranscribing ? "取消" : "关闭") {
                        transcriptionTask?.cancel()
                        dismiss()
                    }
                    .disabled(isTranslating)
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !segments.isEmpty && !isTranslating {
                        Button(selectedSegmentIDs.count == segments.count ? "取消全选" : "全选") {
                            toggleAllSegments()
                        }
                    }

                    Button {
                        startTranscription()
                    } label: {
                        Label("重新识别", systemImage: "arrow.clockwise")
                    }
                    .disabled(isTranscribing || isTranslating || !savedSegmentIDs.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomAction
            }
            .interactiveDismissDisabled(isTranslating)
            .onAppear {
                guard transcriptionTask == nil else { return }
                startTranscription()
            }
            .onDisappear {
                transcriptionTask?.cancel()
                translationTask?.cancel()
                player.pause()
                services.videoTranscriptionService.removeTemporaryVideo(video)
            }
            .onChange(of: scenePhase) {
                guard scenePhase != .active,
                      isTranscribing || isTranslating else {
                    return
                }
                transcriptionTask?.cancel()
                translationTask?.cancel()
                errorTitle = "视频处理已暂停"
                errorMessage = "首版视频翻译需要保持 LangNinja 在前台。返回 App 后可以继续重试，已经保存的片段不会丢失。"
            }
            .alert(
                errorTitle,
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                if !isTranslating && savedSegmentIDs.isEmpty {
                    Button("重试") {
                        errorMessage = nil
                        startTranscription()
                    }
                }
                Button("好", role: .cancel) {
                    errorMessage = nil
                }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
    }

    private var videoPreview: some View {
        VStack(spacing: 10) {
            VideoPlayer(player: player)
                .frame(maxWidth: .infinity)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 18))

            HStack(spacing: 16) {
                Label(video.durationText, systemImage: "clock")
                Label(video.fileSizeText, systemImage: "internaldrive")
                Spacer()
                Text("最长 03:00 · 500 MB")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var processingStatus: some View {
        if isTranscribing {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    ProgressView()
                    Text(processingProgress.stage.displayName)
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    if let fraction = processingProgress.fractionCompleted {
                        Text(fraction, format: .percent.precision(.fractionLength(0)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                if let fraction = processingProgress.fractionCompleted {
                    ProgressView(value: fraction)
                        .tint(.accentColor)
                }
            }
            .padding(.vertical, 4)
        } else if isTranslating {
            VStack(alignment: .leading, spacing: 10) {
                Text("正在翻译 \(translationCompletedCount)/\(activeSelectedSegmentIDs.count)")
                    .font(.subheadline.weight(.medium))
                ProgressView(
                    value: activeSelectedSegmentIDs.isEmpty
                        ? 0
                        : Double(translationCompletedCount) / Double(activeSelectedSegmentIDs.count)
                )
            }
            .padding(.vertical, 4)
        } else if allSelectedSegmentsSaved {
            Label("已翻译并保存到当前会话", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .padding(.vertical, 4)
        } else {
            Label("识别完成，请核对文字后翻译", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private var transcriptContent: some View {
        if isTranscribing && segments.isEmpty {
            HStack(spacing: 10) {
                ProgressView()
                Text("识别结果会按时间顺序显示在这里…")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
        } else if segments.isEmpty {
            ContentUnavailableView {
                Label("没有识别到语音", systemImage: "waveform.slash")
            } description: {
                Text("请确认输入语言正确、视频中有人声，并已下载对应语音模型。")
            } actions: {
                Button("重新识别") {
                    startTranscription()
                }
            }
        } else {
            ForEach($segments) { $segment in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button {
                            toggle(segment.id)
                        } label: {
                            Image(
                                systemName: selectedSegmentIDs.contains(segment.id)
                                    ? "checkmark.circle.fill"
                                    : "circle"
                            )
                            .font(.title3)
                            .foregroundStyle(
                                selectedSegmentIDs.contains(segment.id)
                                    ? Color.accentColor
                                    : Color.secondary
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(isTranslating || savedSegmentIDs.contains(segment.id))

                        Label(segment.timeRangeText, systemImage: "timeline.selection")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)

                        Spacer()

                        if savedSegmentIDs.contains(segment.id) {
                            Label("已保存", systemImage: "checkmark")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.green)
                        }
                    }

                    TextField("识别文字", text: $segment.text, axis: .vertical)
                        .lineLimit(2...8)
                        .disabled(isTranslating || savedSegmentIDs.contains(segment.id))

                    if let translatedText = translatedTexts[segment.id] {
                        Divider()
                        Text(translatedText)
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.vertical, 5)
            }
        }
    }

    private var bottomAction: some View {
        Button {
            if allSelectedSegmentsSaved {
                dismiss()
            } else {
                translationTask = Task {
                    await translateSelectedSegments()
                }
            }
        } label: {
            HStack(spacing: 8) {
                if isTranslating {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(
                        systemName: allSelectedSegmentsSaved
                            ? "checkmark"
                            : "character.book.closed.fill"
                    )
                }
                Text(
                    isTranslating
                        ? "正在翻译…"
                        : allSelectedSegmentsSaved
                            ? "完成"
                            : "翻译并保存"
                )
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                (canTranslate || allSelectedSegmentsSaved)
                    ? Color.accentColor
                    : Color.secondary.opacity(0.3),
                in: .rect(cornerRadius: 16)
            )
        }
        .buttonStyle(.plain)
        .disabled(!canTranslate && !allSelectedSegmentsSaved)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func startTranscription() {
        guard !isTranscribing || transcriptionTask == nil else { return }
        transcriptionTask?.cancel()
        segments = []
        selectedSegmentIDs = []
        translatedTexts = [:]
        processingProgress = VideoProcessingProgress(stage: .inspecting)
        isTranscribing = true
        errorMessage = nil

        transcriptionTask = Task { @MainActor in
            defer {
                isTranscribing = false
                transcriptionTask = nil
            }

            do {
                let modelState = await services.speechModelManager.prepareForUse(sourceLanguage)
                switch modelState {
                case .ready:
                    break
                case .notDownloaded, .downloading:
                    services.speechModelManager.download(sourceLanguage)
                    throw VideoInputError.modelNotPrepared(sourceLanguage.name)
                case let .unavailable(message), let .failed(message):
                    throw VideoReviewError(message)
                case .unknown, .checking:
                    throw VideoInputError.modelNotPrepared(sourceLanguage.name)
                }

                let recognizedSegments = try await services.videoTranscriptionService.transcribe(
                    video,
                    language: sourceLanguage,
                    contextualStrings: contextualStrings
                ) { updatedProgress in
                    processingProgress = updatedProgress
                }
                try Task.checkCancellation()

                segments = recognizedSegments
                selectedSegmentIDs = Set(recognizedSegments.map(\.id))
            } catch is CancellationError {
                return
            } catch {
                errorTitle = "视频识别失败"
                errorMessage = error.localizedDescription
            }
        }
    }

    private func translateSelectedSegments() async {
        let pendingSegments = selectedUnsavedSegments
        guard !pendingSegments.isEmpty, !isTranslating else { return }

        isTranslating = true
        errorMessage = nil
        translationCompletedCount = savedSegmentIDs.intersection(activeSelectedSegmentIDs).count
        defer {
            isTranslating = false
            translationTask = nil
        }

        for segment in pendingSegments {
            do {
                try Task.checkCancellation()
                let translatedText = try await onTranslate(segment)
                translatedTexts[segment.id] = translatedText
                savedSegmentIDs.insert(segment.id)
                translationCompletedCount += 1
            } catch is CancellationError {
                return
            } catch {
                errorTitle = "视频翻译未全部完成"
                errorMessage = "已保存完成的片段。失败片段可以再次点击“翻译并保存”重试。\n\n\(error.localizedDescription)"
                return
            }
        }
    }

    private func toggle(_ id: UUID) {
        if selectedSegmentIDs.contains(id) {
            selectedSegmentIDs.remove(id)
        } else {
            selectedSegmentIDs.insert(id)
        }
    }

    private func toggleAllSegments() {
        if selectedSegmentIDs.count == segments.count {
            selectedSegmentIDs = savedSegmentIDs
        } else {
            selectedSegmentIDs = Set(segments.map(\.id))
        }
    }
}

private struct VideoReviewError: LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}
