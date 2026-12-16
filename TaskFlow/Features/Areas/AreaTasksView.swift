import SwiftUI
import SwiftData

/// The Work task list: a flat view of all incomplete work tasks.
struct AreaTasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @Query(sort: \ReminderListGroup.sortOrder, order: .forward) private var groups: [ReminderListGroup]
    @Query(sort: \ReminderList.sortOrder, order: .forward) private var lists: [ReminderList]
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var allTasks: [TaskItem]

    let areaName: String

    private var displayName: String { "Work" }

    @State private var viewModel: AreaTasksViewModel?
    @State private var editingTask: TaskItem?
    @State private var newTaskConfig: NewTaskSheetConfig?
    @State private var scheduleConfigTask: TaskItem?
    @State private var quickCaptureText = ""
    @FocusState private var quickCaptureFocused: Bool

    var body: some View {
        NavigationStack {
            listContent
                .safeAreaInset(edge: .bottom) {
                    quickCaptureBar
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

    /// New tasks land in this area's single internal list.
    private var defaultListID: ReminderList.ID? {
        viewModel?.area?.inboxBucket?.persistentModelID
    }

    @ViewBuilder
    private var listContent: some View {
        let tasks = viewModel?.filteredTasks() ?? []
        let todayTasks = viewModel?.todayTasks ?? []
        let selectedFilter = viewModel?.selectedFilter ?? .all
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    filterBar(selected: selectedFilter)

                    if selectedFilter == .all {
                        todaySection(tasks: todayTasks)
                    }

                    if !tasks.isEmpty {
                        listSummary(for: tasks, filter: selectedFilter)

                        taskRows(tasks)
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous))
                            .background(
                                RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous)
                                    .fill(Color(.secondarySystemGroupedBackground))
                            )
                    } else if selectedFilter != .all {
                        emptyFilterState(for: selectedFilter)
                    }
                }
                .id("areaListTop")
                .padding(.horizontal, 20)
                .padding(.top, 2)
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(TapGesture().onEnded { quickCaptureFocused = false })
            .refreshable { refresh() }
            .onChange(of: appState.scrollToTopRequestIDs[areaName] ?? 0) { _, _ in
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo("areaListTop", anchor: .top)
                }
            }
        }
        .background(AppTheme.colors.pageBackground.ignoresSafeArea())
    }

    private var quickCaptureBar: some View {
        HStack(spacing: 10) {
            TextField("Add a task...", text: $quickCaptureText)
                .focused($quickCaptureFocused)
                .onSubmit { commitQuickCapture() }
                .submitLabel(.send)
                .textInputAutocapitalization(.sentences)
                .accessibilityIdentifier("quick-capture-field")

            Button {
                commitQuickCapture()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(canCommitQuickCapture ? AppTheme.colors.tint : AppTheme.colors.textTertiary)
            }
            .buttonStyle(.plain)
            .disabled(!canCommitQuickCapture)
            .accessibilityIdentifier("quick-capture-submit")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(AppTheme.colors.pageBackground.opacity(0.96))
    }

    private var canCommitQuickCapture: Bool {
        !quickCaptureText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func commitQuickCapture() {
        let text = quickCaptureText
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            quickCaptureFocused = false
            return
        }
        _ = viewModel?.createTask(title: text)
        quickCaptureText = ""
    }

    @ViewBuilder
    private func taskRows(_ rows: [TaskItem]) -> some View {
        LazyVStack(spacing: 0) {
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
                    showsListName: false,
                    showsRowBackground: false
                )

                if index < rows.count - 1 {
                    Divider()
                        .padding(.leading, 54)
                }
            }
        }
    }

    @ViewBuilder
    private func todaySection(tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Today")
                    .font(AppTheme.fonts.captionSemibold)
                    .foregroundStyle(AppTheme.colors.textSecondary)
                Spacer(minLength: 0)
                if !tasks.isEmpty {
                    Text(tasks.count == 1 ? "1 task" : "\(tasks.count) tasks")
                        .font(AppTheme.fonts.captionSemibold)
                        .foregroundStyle(AppTheme.colors.textSecondary)
                }
            }
            .padding(.horizontal, 4)

            if tasks.isEmpty {
                todayPlaceholder
            } else {
                VStack(spacing: 0) {
                    taskRows(tasks)

                    Divider()
                        .padding(.leading, 54)

                    addTodayRow
                }
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous))
                .background(
                    RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
            }
        }
        .accessibilityIdentifier("area-today-section")
    }

    private var todayPlaceholder: some View {
        VStack(spacing: 10) {
            Text("Nothing due today")
                .font(AppTheme.fonts.subheadline)
                .foregroundStyle(AppTheme.colors.textSecondary)

            Button {
                Haptics.impact(.light)
                newTaskConfig = NewTaskSheetConfig(
                    initialDate: Calendar.current.startOfDay(for: Date()),
                    initialListID: defaultListID
                )
            } label: {
                Label("Add a task for today", systemImage: "plus")
                    .font(AppTheme.fonts.subheadlineSemibold)
                    .foregroundStyle(AppTheme.colors.textOnTint)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(AppTheme.colors.tint, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add a \(displayName) task for today")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(
            RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var addTodayRow: some View {
        Button {
            Haptics.impact(.light)
            newTaskConfig = NewTaskSheetConfig(
                initialDate: Calendar.current.startOfDay(for: Date()),
                initialListID: defaultListID
            )
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.tint)
                    .frame(width: 28, height: 28)
                    .background(AppTheme.colors.tint.opacity(0.12), in: Circle())

                Text("Add a task for today")
                    .font(AppTheme.fonts.subheadline)
                    .foregroundStyle(AppTheme.colors.tint)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add a \(displayName) task for today")
        .accessibilityIdentifier("area-add-today")
    }

    private func listSummary(for tasks: [TaskItem], filter: AreaTaskFilter) -> some View {
        HStack(spacing: 6) {
            Text(summaryTitle(for: tasks, filter: filter))
                .font(AppTheme.fonts.captionSemibold)
                .foregroundStyle(AppTheme.colors.textSecondary)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    private func summaryTitle(for tasks: [TaskItem], filter: AreaTaskFilter) -> String {
        let countLabel = tasks.count == 1 ? "1 task" : "\(tasks.count) tasks"
        switch filter {
        case .all:
            return countLabel
        case .today:
            return "\(countLabel) today"
        case .scheduled:
            return "\(countLabel) scheduled"
        case .noDate:
            return "\(countLabel) with no date"
        }
    }

    private func filterBar(selected: AreaTaskFilter) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(AreaTaskFilter.allCases) { filter in
                    let isSelected = selected == filter
                    Button {
                        viewModel?.selectFilter(filter)
                    } label: {
                        Text(filter.title)
                            .font(AppTheme.fonts.captionSemibold)
                            .foregroundStyle(isSelected ? AppTheme.colors.textOnTint : AppTheme.colors.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule().fill(isSelected ? AppTheme.colors.tint : Color(.secondarySystemGroupedBackground))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("area-filter-\(filter.rawValue)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("area-filter-bar")
    }

    @ViewBuilder
    private func emptyFilterState(for filter: AreaTaskFilter) -> some View {
        VStack(spacing: 6) {
            Text(emptyFilterTitle(for: filter))
                .font(AppTheme.fonts.subheadlineSemibold)
                .foregroundStyle(AppTheme.colors.textPrimary)
            Text(emptyFilterMessage(for: filter))
                .font(AppTheme.fonts.caption)
                .foregroundStyle(AppTheme.colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(
            RoundedRectangle(cornerRadius: AppRadius.extraLarge, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func emptyFilterTitle(for filter: AreaTaskFilter) -> String {
        switch filter {
        case .all, .today:
            return "No tasks"
        case .scheduled:
            return "No scheduled tasks"
        case .noDate:
            return "No undated tasks"
        }
    }

    private func emptyFilterMessage(for filter: AreaTaskFilter) -> String {
        switch filter {
        case .all, .today:
            return "Add a task to get started."
        case .scheduled:
            return "Tasks scheduled after today will appear here."
        case .noDate:
            return "Tasks without a due date will appear here."
        }
    }

    private func bootstrap() {
        if viewModel?.areaName != areaName {
            viewModel = AreaTasksViewModel(modelContext: modelContext, areaName: areaName)
        }
        refresh()
    }

    private func refresh() {
        viewModel?.update(groups: groups, lists: lists, allTasks: allTasks)
    }
}

#Preview("Work") {
    let container = TaskPreviewData.container()
    TaskPreviewData.seedWorkFixture(into: container)
    return AreaTasksView(areaName: AreaNames.work)
        .modelContainer(container)
        .environment(AppState())
}
