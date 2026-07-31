import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppServices.self) private var services
    @AppStorage("builtInDomainSeedVersion")
    private var builtInDomainSeedVersion = 0
    @State private var selectedTab = AppTab.sessions
    @State private var didSeedDomains = false

    var body: some View {
        TabView(selection: $selectedTab) {
            SessionListView()
                .tabItem {
                    Label("会话", systemImage: "text.bubble")
                }
                .tag(AppTab.sessions)

            DomainLibraryView()
                .tabItem {
                    Label("领域", systemImage: "square.grid.2x2")
                }
                .tag(AppTab.domains)

            SpeechModelSettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
                .tag(AppTab.settings)
        }
        .tabViewStyle(.sidebarAdaptable)
        .task {
            guard !didSeedDomains,
                  builtInDomainSeedVersion < DomainSeeder.currentVersion
            else {
                return
            }
            didSeedDomains = true
            do {
                try DomainSeeder.seedIfNeeded(in: modelContext)
                builtInDomainSeedVersion = DomainSeeder.currentVersion
            } catch {
                didSeedDomains = false
            }
        }
        .task {
            await services.speechModelManager.restorePersistentModels()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task {
                await services.speechModelManager.resumePersistentDownloads()
            }
        }
    }
}

private enum AppTab: Hashable {
    case sessions
    case domains
    case settings
}

private struct SpeechModelSettingsView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(AppLanguage.supported) { language in
                        SpeechModelRow(
                            language: language,
                            state: services.speechModelManager.state(for: language)
                        ) {
                            services.speechModelManager.download(language)
                        }
                    }
                } header: {
                    Text("语音模型")
                } footer: {
                    Text("只有“本机模型清单”和“当前模块资源状态”两项 iOS 检查都通过，才会显示已安装。模型可能由系统预装、此前使用或其他 App 下载后共享，因此首次进入时也可能已经可用。")
                }

                Section("隐私") {
                    Label("语音在设备端转换为文字", systemImage: "lock.shield")
                    Text("LangNinja 不会把录音保存到会话或上传到业务云端；翻译时只发送识别后的文字。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("设置")
            .task {
                await services.speechModelManager.refreshAll()
            }
            .refreshable {
                await services.speechModelManager.refreshAll()
            }
        }
    }
}

private struct SpeechModelRow: View {
    let language: AppLanguage
    let state: SpeechModelState
    let download: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .foregroundStyle(.tint)
                .frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.12), in: .circle)

            VStack(alignment: .leading, spacing: 3) {
                Text(language.name)
                    .font(.body.weight(.medium))
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(statusColor)
                    .lineLimit(2)
            }

            Spacer()

            trailingControl
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private var trailingControl: some View {
        switch state {
        case .unknown, .checking:
            ProgressView()
                .controlSize(.small)
        case .notDownloaded:
            Button("下载", action: download)
                .buttonStyle(.bordered)
        case let .downloading(progress):
            VStack(alignment: .trailing, spacing: 4) {
                if let progress {
                    ProgressView(value: progress)
                        .frame(width: 88)
                    Text(progress.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .accessibilityLabel("正在下载")
        case .ready:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel("已安装并通过双重核验")
        case .failed:
            Button("重试", action: download)
                .buttonStyle(.bordered)
        case .unavailable:
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(.secondary)
                .accessibilityLabel("不可用")
        }
    }

    private var statusText: String {
        switch state {
        case .unknown, .checking:
            "正在检查…"
        case .notDownloaded:
            "本机尚未安装"
        case let .downloading(progress):
            if let progress {
                "正在由 iOS 下载并安装 · \(progress.formatted(.percent.precision(.fractionLength(0))))"
            } else {
                "iOS 正在准备下载…"
            }
        case .ready:
            "iOS 双重核验已安装 · \(language.localeIdentifier)"
        case let .unavailable(message), let .failed(message):
            message
        }
    }

    private var statusColor: Color {
        switch state {
        case .ready:
            .green
        case .failed:
            .red
        default:
            .secondary
        }
    }
}
