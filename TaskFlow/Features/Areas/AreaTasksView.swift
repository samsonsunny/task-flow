import SwiftUI
import SwiftData

enum AreaDisplayMode: String, CaseIterable, Identifiable {
    case list
    case board

    static let storageKeyPrefix = "area_display_mode_"
    static let showCompletedStorageKeyPrefix = "area_show_completed_"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: return "List"
        case .board: return "Board"
        }
    }

    var icon: String {
        switch self {
        case .list: return "list.bullet"
        case .board: return "rectangle.split.3x1"
        }
    }
}

/// One domain's tasks: the Work and Personal tabs.
///
/// The list is flat and creation-ordered, so it answers "everything I filed here" rather than
/// "what is due". Board mode shows the same tasks as columns, one per list, so a drag between
/// columns changes the task's list.
struct AreaTasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @Query(sort: \ReminderListGroup.sortOrder, order: .forward) private var groups: [ReminderListGroup]
    @Query(sort: \ReminderList.sortOrder, order: .forward) private var lists: [ReminderList]
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var allTasks: [TaskItem]

    let areaName: String

    @AppStorage private var displayModeRaw: String
    @AppStorage private var showCompleted: Bool

    init(areaName: String, storageKey: String? = nil) {
        self.areaName = areaName
        let key = storageKey ?? areaName
        _displayModeRaw = AppStorage(
            wrappedValue: AreaDisplayMode.list.rawValue,
            AreaDisplayMode.storageKeyPrefix + key
        )
        _showCompleted = AppStorage(
            wrappedValue: false,
            AreaDisplayMode.showCompletedStorageKeyPrefix + key
        )
    }

    private var displayName: String {
        areaDisplayName(areaName)
    }

    private var isWorkArea: Bool {
        areaName == AreaNames.work
    }

    private var emptyStateSymbol: String {
        isWorkArea ? "briefcase" : "person.crop.circle"
    }

    private var emptyStateTitle: String {
        "No \(displayName.lowercased()) tasks yet"
    }

    private var emptyStateMessage: String {
        isWorkArea
            ? "Tasks you file under Work will show up here."
            : "Tasks you file under Personal will show up here."
    }

    private var displayMode: AreaDisplayMode {
        AreaDisplayMode(rawValue: displayModeRaw) ?? .list
    }

    @State private var viewModel: AreaTasksViewModel?
    @State private var editingTask: TaskItem?
    @State private var newTaskConfig: NewTaskSheetConfig?
    @State private var scheduleConfigTask: TaskItem?

    private var displayModeBinding: Binding<AreaDisplayMode> {
        Binding(
            get: { displayMode },
            set: { displayModeRaw = $0.rawValue }
        )
    }

    var body: some View {
        NavigationStack {
            content
                .overlay(alignment: .bottomTrailing) {
                    FloatingAddButton {
                        newTaskConfig = NewTaskSheetConfig(
                            initialDate: nil,
                            initialListID: defaultListID
                        )
                    }
                }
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
                .navigationTitle(displayName)
                .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Display Mode", selection: displayModeBinding) {
                        ForEach(AreaDisplayMode.allCases) { mode in
                            Label(mode.title, systemImage: mode.icon)
                                .tag(mode)
                        }
                    }

                    Divider()

                    Toggle("Show Completed", isOn: $showCompleted)
                } label: {
                    Image(systemName: showCompleted ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(showCompleted ? AppTheme.colors.tint : AppTheme.colors.textPrimary)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Filter")
            }
        }
                // Pushed rather than presented: the editor's toolbar buttons need a real stack.
                .navigationDestination(item: $editingTask) { task in
                    ReminderEditorView(task: task, embedInNavigationStack: false)
                }
        }
        .onAppear(perform: bootstrap)
        .onChange(of: areaName) { _, _ in bootstrap() }
        .onChange(of: groups) { _, _ in refresh() }
        .onChange(of: lists) { _, _ in refresh() }
        .onChange(of: allTasks) { _, _ in refresh() }
        .onChange(of: showCompleted) { _, value in
            viewModel?.setShowCompleted(value)
        }
        .onChange(of: editingTask) { _, task in
            if task == nil { refresh() }
        }
        .sheet(item: $newTaskConfig) { config in
            ReminderEditorView(initialDate: config.initialDate, initialListID: config.initialListID)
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

    /// New tasks land in this area's Inbox bucket.
    private var defaultListID: ReminderList.ID? {
        guard let area = viewModel?.area else { return nil }
        return (
            area.inboxBucket
            ?? lists.first { $0.group?.persistentModelID == area.persistentModelID }
        )?.persistentModelID
    }

    @ViewBuilder
    private var content: some View {
        if displayMode == .board, let viewModel {
            AreaBoardView(
                viewModel: viewModel,
                onEditTask: { editingTask = $0 },
                onNewTask: { list in
                    newTaskConfig = NewTaskSheetConfig(
                        initialDate: nil,
                        initialListID: list.persistentModelID
                    )
                }
            )
        } else {
            listContent
        }
    }

    @ViewBuilder
    private var listContent: some View {
        Group {
            if viewModel?.tasks.isEmpty ?? true {
                emptyState
            } else {
                let tasks = viewModel?.tasks ?? []
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            listSummary(for: tasks)

                            LazyVStack(spacing: 0) {
                                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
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

                                    if index < tasks.count - 1 {
                                        Divider()
                                            .padding(.leading, 54)
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous))
                            .background(
                                RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous)
                                    .fill(Color(.secondarySystemGroupedBackground))
                            )
                        }
                        .id("areaListTop")
                        .padding(.horizontal, 20)
                        .padding(.top, 2)
                        .padding(.bottom, 100)
                    }
                    .scrollIndicators(.hidden)
                    .refreshable { refresh() }
                    .onChange(of: appState.scrollToTopRequestIDs[areaName] ?? 0) { _, _ in
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo("areaListTop", anchor: .top)
                        }
                    }
                }
            }
        }
        .background(AppTheme.colors.pageBackground.ignoresSafeArea())
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(AppTheme.colors.tint.opacity(0.10))
                    .frame(width: 84, height: 84)
                Image(systemName: emptyStateSymbol)
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(AppTheme.colors.tint)
            }

            VStack(spacing: 6) {
                Text(emptyStateTitle)
                    .font(AppTheme.fonts.title)
                    .foregroundStyle(AppTheme.colors.textPrimary)
                Text(emptyStateMessage)
                    .font(AppTheme.fonts.subheadline)
                    .foregroundStyle(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                Haptics.impact(.light)
                newTaskConfig = NewTaskSheetConfig(
                    initialDate: nil,
                    initialListID: defaultListID
                )
            } label: {
                Label("New Task", systemImage: "plus")
                    .font(AppTheme.fonts.subheadlineSemibold)
                    .foregroundStyle(AppTheme.colors.textOnTint)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .background(AppTheme.colors.tint, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New \(displayName) task")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 32)
        .padding(.bottom, 60)
    }

    private func listSummary(for tasks: [TaskItem]) -> some View {
        let listCount = viewModel?.boardLists.count ?? 0
        return HStack(spacing: 6) {
            Text(tasks.count == 1 ? "1 task" : "\(tasks.count) tasks")
                .font(AppTheme.fonts.captionSemibold)
                .foregroundStyle(AppTheme.colors.textSecondary)

            if listCount > 0 {
                Text("·")
                    .foregroundStyle(AppTheme.colors.textTertiary)
                Text(listCount == 1 ? "1 list" : "\(listCount) lists")
                    .font(AppTheme.fonts.caption)
                    .foregroundStyle(AppTheme.colors.textTertiary)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    private func bootstrap() {
        if viewModel?.areaName != areaName {
            viewModel = AreaTasksViewModel(modelContext: modelContext, areaName: areaName)
            viewModel?.setShowCompleted(showCompleted)
        }
        refresh()
    }

    private func refresh() {
        viewModel?.update(groups: groups, lists: lists, allTasks: allTasks)
    }
}

#Preview("Work") {
    let container = TaskPreviewData.container()
    TaskPreviewData.seedBothAreasFixture(into: container)
    return AreaTasksView(areaName: AreaNames.work)
        .modelContainer(container)
        .environment(AppState())
}

#Preview("Personal") {
    let container = TaskPreviewData.container()
    TaskPreviewData.seedBothAreasFixture(into: container)
    return AreaTasksView(areaName: AreaNames.personal)
        .modelContainer(container)
        .environment(AppState())
}
