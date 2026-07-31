import SwiftData
import SwiftUI
import UIKit

struct SessionDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppServices.self) private var services
    @Bindable var session: TranslationSession

    @State private var inputSpeaker = TranslationSpeaker.me

    private var orderedSegments: [TranslationSegment] {
        session.segments.sorted(using: KeyPathComparator(\.createdAt))
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    sessionHeader

                    if orderedSegments.isEmpty {
                        ContentUnavailableView {
                            Label("准备开始翻译", systemImage: "character.viewfinder")
                        } description: {
                            Text("在下方输入文字、点击麦克风说话，或通过照片和视频获取文字。")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 48)
                    } else {
                        ForEach(orderedSegments) { segment in
                            SegmentView(
                                segment: segment,
                                onCopy: {
                                    UIPasteboard.general.string = segment.translatedText
                                },
                                onDelete: {
                                    delete(segment)
                                }
                            )
                            .id(segment.id)
                        }
                        .padding(.horizontal)
                    }
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .onChange(of: session.segments.count) {
                guard let lastID = orderedSegments.last?.id else { return }
                withAnimation {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
        }
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        session.archivedAt = session.archivedAt == nil ? .now : nil
                        session.updatedAt = .now
                        try? modelContext.save()
                    } label: {
                        Label(
                            session.archivedAt == nil ? "归档会话" : "恢复会话",
                            systemImage: session.archivedAt == nil ? "archivebox" : "arrow.uturn.backward"
                        )
                    }
                } label: {
                    Label("更多", systemImage: "ellipsis")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            TranslationComposerView(
                session: session,
                speaker: $inputSpeaker
            )
        }
    }

    private var sessionHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: session.domainSystemImage)
                    .foregroundStyle(.tint)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.12), in: .circle)

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.domainName)
                        .font(.headline)
                    Text(session.domainSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                ContextPill(
                    title: session.myLanguage.shortName,
                    systemImage: "person.fill"
                )
                Image(systemName: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                ContextPill(
                    title: session.otherLanguage.shortName,
                    systemImage: "person"
                )
                Spacer()
                ContextPill(
                    title: services.translationMode.displayName,
                    systemImage: services.translationMode.systemImage
                )
            }
        }
        .padding()
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private func delete(_ segment: TranslationSegment) {
        session.segments.removeAll(where: { $0.id == segment.id })
        modelContext.delete(segment)
        session.updatedAt = .now
        try? modelContext.save()
    }
}

private struct ContextPill: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(.quaternary, in: .capsule)
    }
}

private struct SegmentView: View {
    let segment: TranslationSegment
    let onCopy: () -> Void
    let onDelete: () -> Void

    private var sourceLanguage: AppLanguage {
        AppLanguage.language(for: segment.sourceLanguageCode)
    }

    private var isMe: Bool {
        segment.speaker == .me
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if isMe {
                Spacer(minLength: 44)
            }

            VStack(alignment: isMe ? .trailing : .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(segment.speaker.displayName)
                    Text(sourceLanguage.shortName)
                    Text(segment.createdAt, format: .dateTime.hour().minute())

                    if segment.isDemoTranslation {
                        Text("演示")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                    }

                    if segment.inputKind != .text {
                        Label(
                            segment.inputKind.displayName,
                            systemImage: segment.inputKind.systemImage
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tint)
                    }

                    if let mediaTimeRangeText = segment.mediaTimeRangeText {
                        Text(mediaTimeRangeText)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 8) {
                    Text(segment.sourceText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    Divider()

                    Text(segment.translatedText)
                        .font(.body)
                        .textSelection(.enabled)
                }
                .padding(12)
                .background(
                    isMe
                        ? Color.accentColor.opacity(0.14)
                        : Color(uiColor: .secondarySystemGroupedBackground),
                    in: .rect(cornerRadius: 16)
                )
                .overlay {
                    if !isMe {
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(
                                Color(uiColor: .separator).opacity(0.35),
                                lineWidth: 0.5
                            )
                    }
                }
            }
            .frame(maxWidth: 620, alignment: isMe ? .trailing : .leading)

            if !isMe {
                Spacer(minLength: 44)
            }
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            Button(action: onCopy) {
                Label("复制译文", systemImage: "doc.on.doc")
            }
            Button(role: .destructive, action: onDelete) {
                Label("删除片段", systemImage: "trash")
            }
        }
    }
}
