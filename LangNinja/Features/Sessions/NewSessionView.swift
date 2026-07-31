import SwiftData
import SwiftUI

struct NewSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DomainProfile.sortOrder)
    private var domains: [DomainProfile]

    var onCreated: ((UUID) -> Void)?

    @State private var myLanguageCode = "zh-Hans"
    @State private var otherLanguageCode = "ja"
    @State private var selectedDomainID: UUID?
    @State private var isAddingDomain = false

    private var selectedDomain: DomainProfile? {
        domains.first(where: { $0.id == selectedDomainID })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("我的语言", selection: $myLanguageCode) {
                        ForEach(AppLanguage.supported) { language in
                            Text(language.name).tag(language.code)
                        }
                    }

                    Picker("对方语言", selection: $otherLanguageCode) {
                        ForEach(AppLanguage.supported) { language in
                            Text(language.name).tag(language.code)
                        }
                    }

                    Button {
                        let previousMyLanguage = myLanguageCode
                        myLanguageCode = otherLanguageCode
                        otherLanguageCode = previousMyLanguage
                    } label: {
                        Label("交换双方语言", systemImage: "arrow.up.arrow.down")
                    }
                } header: {
                    Text("双方语言")
                } footer: {
                    Text("App 不自动猜测语种。每次输入都由你明确选择说话方。")
                }

                Section {
                    Picker("领域", selection: $selectedDomainID) {
                        ForEach(domains) { domain in
                            Label(domain.name, systemImage: domain.systemImage)
                                .tag(Optional(domain.id))
                        }
                    }

                    if let selectedDomain {
                        Label(selectedDomain.summary, systemImage: "info.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        isAddingDomain = true
                    } label: {
                        Label("新增领域", systemImage: "plus.circle")
                    }
                } header: {
                    Text("交流领域")
                } footer: {
                    Text("专业术语和翻译规则由系统维护，用户无需配置术语表。")
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("新建会话")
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
                    createSession()
                } label: {
                    Text("创建并开始")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedDomain == nil || myLanguageCode == otherLanguageCode)
                .frame(maxWidth: 608)
                .padding(.horizontal)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
            .onAppear {
                if selectedDomainID == nil {
                    selectedDomainID = domains.first?.id
                }
            }
            .onChange(of: myLanguageCode) {
                if myLanguageCode == otherLanguageCode {
                    otherLanguageCode = AppLanguage.supported.first(where: { $0.code != myLanguageCode })?.code ?? "ja"
                }
            }
            .onChange(of: otherLanguageCode) {
                if myLanguageCode == otherLanguageCode {
                    myLanguageCode = AppLanguage.supported.first(where: { $0.code != otherLanguageCode })?.code ?? "zh-Hans"
                }
            }
            .sheet(isPresented: $isAddingDomain) {
                AddDomainView { newDomainID in
                    selectedDomainID = newDomainID
                }
            }
        }
        .presentationSizing(.form)
    }

    private func createSession() {
        guard let selectedDomain else { return }
        let myLanguage = AppLanguage.language(for: myLanguageCode)
        let otherLanguage = AppLanguage.language(for: otherLanguageCode)
        let session = TranslationSession(
            title: "\(myLanguage.shortName) ⇄ \(otherLanguage.shortName)",
            myLanguageCode: myLanguageCode,
            otherLanguageCode: otherLanguageCode,
            domain: selectedDomain
        )
        modelContext.insert(session)
        try? modelContext.save()
        onCreated?(session.id)
        dismiss()
    }
}
