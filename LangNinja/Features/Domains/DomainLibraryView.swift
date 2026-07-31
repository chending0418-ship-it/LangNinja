import SwiftData
import SwiftUI

struct DomainLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \DomainProfile.sortOrder)
    private var domains: [DomainProfile]

    @State private var isAddingDomain = false
    @State private var deleteTarget: DomainProfile?

    private var builtInDomains: [DomainProfile] {
        domains.filter(\.isBuiltIn)
    }

    private var customDomains: [DomainProfile] {
        domains.filter { !$0.isBuiltIn }
    }

    var body: some View {
        NavigationStack {
            Group {
                if horizontalSizeClass == .regular {
                    domainGrid
                } else {
                    domainList
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("领域")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAddingDomain = true
                    } label: {
                        Label("添加领域", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $isAddingDomain) {
                AddDomainView()
            }
            .confirmationDialog(
                "删除这个领域？",
                isPresented: Binding(
                    get: { deleteTarget != nil },
                    set: { if !$0 { deleteTarget = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let deleteTarget {
                        modelContext.delete(deleteTarget)
                        try? modelContext.save()
                    }
                    deleteTarget = nil
                }
                Button("取消", role: .cancel) {
                    deleteTarget = nil
                }
            }
        }
    }

    private var domainList: some View {
        List {
            Section("系统领域") {
                ForEach(builtInDomains) { domain in
                    DomainRow(domain: domain)
                }
            }

            Section {
                if customDomains.isEmpty {
                    Text("你可以添加任何交流领域，术语和专家规则由系统负责。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(customDomains) { domain in
                        DomainRow(domain: domain)
                            .swipeActions {
                                Button(role: .destructive) {
                                    deleteTarget = domain
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                    }
                }
            } header: {
                Text("我的领域")
            } footer: {
                Text("领域配置只保存在本机。删除领域不会影响已经创建的翻译会话。")
            }
        }
        .listStyle(.insetGrouped)
    }

    private var domainGrid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                DomainGridSection(title: "系统领域", domains: builtInDomains)

                VStack(alignment: .leading, spacing: 12) {
                    Text("我的领域")
                        .font(.title3.weight(.semibold))

                    if customDomains.isEmpty {
                        ContentUnavailableView {
                            Label("还没有自定义领域", systemImage: "square.grid.2x2")
                        } description: {
                            Text("添加需要的交流领域，术语和专家规则由系统负责。")
                        } actions: {
                            Button("添加领域") {
                                isAddingDomain = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 260), spacing: 16)],
                            spacing: 16
                        ) {
                            ForEach(customDomains) { domain in
                                DomainCard(domain: domain)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            deleteTarget = domain
                                        } label: {
                                            Label("删除领域", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
            .padding()
        }
    }
}

private struct DomainGridSection: View {
    let title: String
    let domains: [DomainProfile]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.weight(.semibold))

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 260), spacing: 16)],
                spacing: 16
            ) {
                ForEach(domains) { domain in
                    DomainCard(domain: domain)
                }
            }
        }
    }
}

private struct DomainCard: View {
    let domain: DomainProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: domain.systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 44, height: 44)
                .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 12))

            Text(domain.name)
                .font(.headline)

            Text(domain.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Spacer(minLength: 0)

            if !domain.terminology.isEmpty {
                Label("\(domain.terminology.count) 条专业术语", systemImage: "text.book.closed")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                Label("等待生成专家配置", systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
        .padding()
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: .rect(cornerRadius: 18)
        )
    }
}

private struct DomainRow: View {
    let domain: DomainProfile

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: domain.systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: .circle)

            VStack(alignment: .leading, spacing: 3) {
                Text(domain.name)
                    .font(.headline)
                Text(domain.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if !domain.terminology.isEmpty {
                    Text("已准备 \(domain.terminology.count) 条专业术语")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                } else if !domain.isBuiltIn {
                    Text("等待模型生成专家配置")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
