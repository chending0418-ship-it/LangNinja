import SwiftData
import SwiftUI

struct SessionListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TranslationSession.updatedAt, order: .reverse)
    private var allSessions: [TranslationSession]

    @State private var scope = SessionScope.active
    @State private var searchText = ""
    @State private var isCreatingSession = false
    @State private var deleteTarget: TranslationSession?
    @State private var selectedSessionID: UUID?

    private var visibleSessions: [TranslationSession] {
        allSessions.filter { session in
            let matchesScope = switch scope {
            case .active: session.archivedAt == nil
            case .archived: session.archivedAt != nil
            }
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = query.isEmpty
                || session.title.localizedCaseInsensitiveContains(query)
                || session.domainName.localizedCaseInsensitiveContains(query)
            return matchesScope && matchesSearch
        }
    }

    private var selectedSession: TranslationSession? {
        visibleSessions.first(where: { $0.id == selectedSessionID })
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                Picker("会话状态", selection: $scope) {
                    ForEach(SessionScope.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 10)

                if visibleSessions.isEmpty {
                    ContentUnavailableView {
                        Label(
                            scope == .active ? "还没有翻译会话" : "归档为空",
                            systemImage: scope == .active ? "text.bubble" : "archivebox"
                        )
                    } description: {
                        Text(scope == .active ? "创建一个会话，选择双方语言和交流领域。" : "归档的会话会显示在这里。")
                    } actions: {
                        if scope == .active {
                            Button("新建会话") {
                                isCreatingSession = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(selection: $selectedSessionID) {
                        ForEach(visibleSessions) { session in
                            NavigationLink(value: session.id) {
                                SessionRow(session: session)
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    toggleArchive(session)
                                } label: {
                                    Label(
                                        session.archivedAt == nil ? "归档" : "恢复",
                                        systemImage: session.archivedAt == nil ? "archivebox" : "arrow.uturn.backward"
                                    )
                                }
                                .tint(.indigo)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    deleteTarget = session
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("会话")
            .searchable(text: $searchText, prompt: "搜索会话或领域")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreatingSession = true
                    } label: {
                        Label("新建会话", systemImage: "plus")
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 420)
        } detail: {
            if let selectedSession {
                SessionDetailView(session: selectedSession)
                    .id(selectedSession.id)
            } else {
                ContentUnavailableView {
                    Label("选择一个会话", systemImage: "text.bubble")
                } description: {
                    Text("在左侧选择会话，或新建一次翻译。")
                } actions: {
                    Button("新建会话") {
                        isCreatingSession = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .sheet(isPresented: $isCreatingSession) {
            NewSessionView { newSessionID in
                selectedSessionID = newSessionID
            }
        }
        .confirmationDialog(
            "永久删除这个会话？",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("永久删除", role: .destructive) {
                if let deleteTarget {
                    if selectedSessionID == deleteTarget.id {
                        selectedSessionID = nil
                    }
                    modelContext.delete(deleteTarget)
                    try? modelContext.save()
                }
                deleteTarget = nil
            }
            Button("取消", role: .cancel) {
                deleteTarget = nil
            }
        } message: {
            Text("原文和译文会从本机删除，且无法恢复。")
        }
        .onChange(of: scope) {
            guard selectedSession == nil else { return }
            selectedSessionID = nil
        }
    }

    private func toggleArchive(_ session: TranslationSession) {
        withAnimation {
            session.archivedAt = session.archivedAt == nil ? .now : nil
            session.updatedAt = .now
            try? modelContext.save()
        }
    }
}

private struct SessionRow: View {
    let session: TranslationSession

    private var latestTranslation: String? {
        session.segments
            .max(by: { $0.createdAt < $1.createdAt })?
            .translatedText
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: session.domainSystemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: .circle)

            VStack(alignment: .leading, spacing: 4) {
                Text(session.title)
                    .font(.headline)
                    .lineLimit(1)

                Text("\(session.myLanguage.shortName) ⇄ \(session.otherLanguage.shortName) · \(session.domainName)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if let latestTranslation {
                        Text(latestTranslation)
                            .lineLimit(1)
                    } else {
                        Text("尚未开始")
                    }

                    Text("·")

                    Text(session.updatedAt, format: .relative(presentation: .named))
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 6)
    }
}

private enum SessionScope: String, CaseIterable, Identifiable {
    case active
    case archived

    var id: String { rawValue }

    var title: String {
        switch self {
        case .active: "进行中"
        case .archived: "已归档"
        }
    }
}
