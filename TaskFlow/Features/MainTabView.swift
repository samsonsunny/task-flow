import SwiftUI
import SwiftData

/// Root view: Work tasks only.
struct MainTabView: View {
    var body: some View {
        AreaTasksView(areaName: AreaNames.work)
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
    TaskPreviewData.seedWorkFixture(into: container)
    return MainTabView()
        .modelContainer(container)
        .environment(AppState())
}
