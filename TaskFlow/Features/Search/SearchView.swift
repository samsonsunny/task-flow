import SwiftUI
import SwiftData

/// The Search root tab content: finds incomplete tasks across both domains and groups the
/// matches by domain. Settings remain reachable from the gear in the navigation bar.
///
/// The enclosing `NavigationStack` and the search field are provided by `MainTabView`, which
/// hosts this view in a `Tab(role: .search)`.
struct SearchView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \ReminderListGroup.sortOrder, order: .forward) private var groups: [ReminderListGroup]
    @Query(sort: \ReminderList.sortOrder, order: .forward) private var lists: [ReminderList]
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var allTasks: [TaskItem]

    @Binding var query: String

    @State private var viewModel: SearchViewModel?
    @State private var editingTask: TaskItem?
    @State private var scheduleConfigTask: TaskItem?
    @State private var isShowingSettings = false

    var body: some View {
        content
            .background(AppTheme.colors.pageBackground.ignoresSafeArea())
            .overlay(alignment: .top) {
                if let pending = viewModel?.pendingUndo {
                    UndoToast(title: pending.task.safeTitle) {
                        viewModel?.undoCompletion()
                    }
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: viewModel?.pendingUndo?.id)
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(item: $editingTask) { task in
                ReminderEditorView(task: task, embedInNavigationStack: false)
            }
            .onAppear {
                bootstrap()
                refresh()
            }
            .onChange(of: groups) { _, _ in refresh() }
            .onChange(of: lists) { _, _ in refresh() }
            .onChange(of: allTasks) { _, _ in refresh() }
            .onChange(of: query) { _, _ in refresh() }
            .onChange(of: editingTask) { _, task in
                if task == nil { refresh() }
            }
            .sheet(isPresented: $isShowingSettings) {
                MoreView()
            }
            .sheet(item: $scheduleConfigTask) { task in
                TaskScheduleDatePickerSheet(
                    isPresented: Binding(
                        get: { scheduleConfigTask != nil },
                        set: { if !$0 { scheduleConfigTask = nil } }
                    ),
                    initialDueDate: task.dueDate,
                    initialFocus: task.dueDate == nil ? .date : .time,
                    onCommit: { dueDate, hasTime in
                        viewModel?.scheduleTask(task, dueDate: dueDate, hasTime: hasTime)
                    }
                )
            }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel?.hasQuery != true {
            idleState
        } else if viewModel?.resultCount == 0 {
            ContentUnavailableView.search(text: viewModel?.normalizedQuery ?? "")
        } else {
            resultsList
        }
    }

    private var idleState: some View {
        ContentUnavailableView {
            Label {
                Text("Search your tasks")
            } icon: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(AppTheme.colors.textTertiary)
            }
        } description: {
            Text("Find a task by title or notes across Work and Home.")
                .foregroundStyle(AppTheme.colors.textSecondary)
        }
    }

    private var resultsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                domainSection(title: areaDisplayName(AreaNames.work), tasks: viewModel?.workResults ?? [])
                domainSection(title: areaDisplayName(AreaNames.personal), tasks: viewModel?.homeResults ?? [])
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .scrollIndicators(.hidden)
        .refreshable { refresh() }
    }

    @ViewBuilder
    private func domainSection(title: String, tasks: [TaskItem]) -> some View {
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(AppTheme.colors.textSecondary)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    taskRows(tasks)
                }
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous))
                .background(
                    RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
            }
            .accessibilityIdentifier("search-section-\(title)")
        }
    }

    @ViewBuilder
    private func taskRows(_ rows: [TaskItem]) -> some View {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, task in
            TaskRowView(
                task: task,
                isCompletedVisualState: task.isCompleted ?? false,
                onToggleCompletion: {
                    Haptics.impact(.light)
                    viewModel?.toggleCompletion(for: task)
                },
                onDueDateAction: { action in
                    if action == .custom {
                        scheduleConfigTask = task
                    } else {
                        viewModel?.rescheduleTask(task, to: action)
                    }
                },
                onDelete: { viewModel?.delete(task) },
                onTap: { editingTask = task },
                showsDueDate: true,
                showsListName: true,
                showsRowBackground: false
            )

            if index < rows.count - 1 {
                Divider()
                    .padding(.leading, 54)
            }
        }
    }

    private func bootstrap() {
        if viewModel == nil {
            viewModel = SearchViewModel(modelContext: modelContext)
        }
    }

    private func refresh() {
        viewModel?.update(groups: groups, lists: lists, allTasks: allTasks, query: query)
    }
}

#Preview {
    let container = TaskPreviewData.container()
    TaskPreviewData.seedBothAreasFixture(into: container)
    return NavigationStack {
        SearchView(query: .constant(""))
    }
    .modelContainer(container)
    .environment(AppState())
}
