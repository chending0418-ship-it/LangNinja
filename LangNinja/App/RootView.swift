import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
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
    }
}

private enum AppTab: Hashable {
    case sessions
    case domains
}
