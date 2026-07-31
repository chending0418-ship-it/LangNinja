import SwiftUI
import UIKit

struct PhotoTranslationReviewView: View {
    @Environment(\.dismiss) private var dismiss

    let photo: PreparedPhoto
    let sourceLanguage: AppLanguage
    let targetLanguage: AppLanguage
    let contextualStrings: [String]
    let recognitionService: any ImageTextRecognitionService
    let onTranslate: @MainActor (String) async throws -> Void

    @State private var blocks: [RecognizedTextBlock] = []
    @State private var selectedBlockIDs = Set<UUID>()
    @State private var editableText = ""
    @State private var isRecognizing = true
    @State private var isTranslating = false
    @State private var errorTitle = "照片识别失败"
    @State private var errorMessage: String?

    private var canTranslate: Bool {
        !editableText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isRecognizing
            && !isTranslating
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    photoPreview
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                Section {
                    recognitionContent
                } header: {
                    HStack {
                        Text("识别到的文字")
                        Spacer()
                        if !blocks.isEmpty {
                            Text("已选 (selectedBlockIDs.count)/(blocks.count)")
                                .textCase(nil)
                        }
                    }
                } footer: {
                    Text("点击文字块选择或取消。低置信度内容建议在翻译前核对。")
                }

                Section("翻译前确认") {
                    TextEditor(text: $editableText)
                        .frame(minHeight: 140)
                        .accessibilityLabel("待翻译文字")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("(sourceLanguage.shortName) → (targetLanguage.shortName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                    .disabled(isTranslating)
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !blocks.isEmpty {
                        Button(selectedBlockIDs.count == blocks.count ? "取消全选" : "全选") {
                            toggleAllBlocks()
                        }
                        .disabled(isRecognizing || isTranslating)
                    }

                    Button {
                        Task {
                            await recognizeText()
                        }
                    } label: {
                        Label("重新识别", systemImage: "arrow.clockwise")
                    }
                    .disabled(isRecognizing || isTranslating)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task {
                        await translate()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isTranslating {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "character.book.closed.fill")
                        }
                        Text(isTranslating ? "正在翻译…" : "翻译并保存")
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        canTranslate ? Color.accentColor : Color.secondary.opacity(0.3),
                        in: .rect(cornerRadius: 16)
                    )
                }
                .buttonStyle(.plain)
                .disabled(!canTranslate)
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .interactiveDismissDisabled(isTranslating)
            .task(id: photo.id) {
                await recognizeText()
            }
            .alert(
                errorTitle,
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("好", role: .cancel) {
                    errorMessage = nil
                }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
    }

    @ViewBuilder
    private var photoPreview: some View {
        if let image = UIImage(data: photo.imageData) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 280)
                .clipShape(.rect(cornerRadius: 18))
                .padding(.horizontal)
                .padding(.vertical, 8)
                .accessibilityLabel("待识别照片")
        }
    }

    @ViewBuilder
    private var recognitionContent: some View {
        if isRecognizing {
            HStack(spacing: 10) {
                ProgressView()
                Text("正在设备端识别(sourceLanguage.name)文字…")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
        } else if blocks.isEmpty {
            ContentUnavailableView {
                Label("没有识别到文字", systemImage: "text.viewfinder")
            } description: {
                Text("请换一张更清晰的照片，或返回后直接输入文字。")
            } actions: {
                Button("重新识别") {
                    Task {
                        await recognizeText()
                    }
                }
            }
        } else {
            ForEach(blocks) { block in
                Button {
                    toggle(block)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(
                            systemName: selectedBlockIDs.contains(block.id)
                                ? "checkmark.circle.fill"
                                : "circle"
                        )
                        .font(.title3)
                        .foregroundStyle(
                            selectedBlockIDs.contains(block.id)
                                ? Color.accentColor
                                : Color.secondary
                        )

                        VStack(alignment: .leading, spacing: 5) {
                            Text(block.text)
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if block.confidence < 0.6 {
                                Label("请核对识别结果", systemImage: "exclamationmark.triangle")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isTranslating)
                .accessibilityValue(selectedBlockIDs.contains(block.id) ? "已选择" : "未选择")
            }
        }
    }

    private func recognizeText() async {
        guard !isTranslating else { return }
        isRecognizing = true
        errorMessage = nil

        do {
            let recognizedBlocks = try await recognitionService.recognize(
                imageData: photo.imageData,
                language: sourceLanguage,
                contextualStrings: contextualStrings
            )
            try Task.checkCancellation()

            blocks = recognizedBlocks
            selectedBlockIDs = Set(recognizedBlocks.map(\.id))
            rebuildEditableText()

            if recognizedBlocks.isEmpty {
                errorTitle = "没有识别到文字"
                errorMessage = PhotoInputError.noTextFound.localizedDescription
            }
        } catch is CancellationError {
            return
        } catch {
            blocks = []
            selectedBlockIDs = []
            editableText = ""
            errorTitle = "照片识别失败"
            errorMessage = error.localizedDescription
        }

        isRecognizing = false
    }

    private func toggle(_ block: RecognizedTextBlock) {
        if selectedBlockIDs.contains(block.id) {
            selectedBlockIDs.remove(block.id)
        } else {
            selectedBlockIDs.insert(block.id)
        }
        rebuildEditableText()
    }

    private func toggleAllBlocks() {
        if selectedBlockIDs.count == blocks.count {
            selectedBlockIDs = []
        } else {
            selectedBlockIDs = Set(blocks.map(\.id))
        }
        rebuildEditableText()
    }

    private func rebuildEditableText() {
        editableText = RecognizedTextSelection.combinedText(
            from: blocks,
            selectedIDs: selectedBlockIDs
        )
    }

    private func translate() async {
        let text = editableText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isTranslating else { return }

        isTranslating = true
        defer { isTranslating = false }

        do {
            try await onTranslate(text)
            dismiss()
        } catch {
            errorTitle = "翻译失败"
            errorMessage = error.localizedDescription
        }
    }
}
