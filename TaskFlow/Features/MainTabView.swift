import SwiftUI
import SwiftData

/// The app's root navigation surface.
///
/// Work and Home are regular tabs; Search is a dedicated search-role tab, so the system
/// presents it separately from the domain tabs. Settings live behind the gear in Search.
/// Projects/lists never become tabs.
struct MainTabView: View {
    enum AppTab: Hashable {
        case work
        case home
        case search
    }

    @State private var selectedTab: AppTab = .home
    @State private var searchQuery = ""

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                AreaTasksView(areaName: AreaNames.personal)
            }

            Tab("Work", systemImage: "briefcase.fill", value: AppTab.work) {
                AreaTasksView(areaName: AreaNames.work)
            }

            Tab(value: AppTab.search, role: .search) {
                NavigationStack {
                    SearchView(query: $searchQuery)
                }
            }
        }
        .searchable(text: $searchQuery)
        .tabViewSearchActivation(.searchTabSelection)
        .onChange(of: selectedTab) { _, tab in
            if tab != .search {
                searchQuery = ""
            }
        }
    }
}

#Preview("Empty State") {
    let container = TaskPreviewData.container()
    TaskPreviewData.seedDefaultAreas(in: container.mainContext)
    return MainTabView()
        .modelContainer(container)
        .environment(AppState())
}

#Preview("With Tasks") {
    let container = TaskPreviewData.container()
    TaskPreviewData.seedBothAreasFixture(into: container)
    return MainTabView()
        .modelContainer(container)
        .environment(AppState())
}
