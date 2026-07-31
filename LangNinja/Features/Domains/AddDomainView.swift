import SwiftData
import SwiftUI

struct AddDomainView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var onAdded: ((UUID) -> Void)?

    @State private var name = ""
    @State private var summary = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例如：一级方程式赛车", text: $name)
                    TextField("使用场景（可选）", text: $summary, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text("领域")
                } footer: {
                    Text("只需要描述领域和场景，不需要准备术语表。")
                }

                Section {
                    Label("领域专家配置和术语将在接入模型后自动生成，并只保存在本机。", systemImage: "sparkles")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("添加领域")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    addDomain()
                } label: {
                    Text("添加领域")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .frame(maxWidth: 608)
                .padding(.horizontal)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
        }
        .presentationSizing(.form)
    }

    private func addDomain() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = DomainProfile(
            name: cleanName,
            summary: cleanSummary.isEmpty ? "\(cleanName)相关的专业交流" : cleanSummary,
            systemImage: "sparkles",
            expertInstruction: "熟悉\(cleanName)领域的概念、术语和实际交流习惯，避免字面误译。",
            isBuiltIn: false,
            sortOrder: 1_000
        )
        modelContext.insert(domain)
        try? modelContext.save()
        onAdded?(domain.id)
        dismiss()
    }
}
