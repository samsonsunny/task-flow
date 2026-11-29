import SwiftData
import SwiftUI

struct DomainTasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var lists: [ReminderList]
    @Query private var groups: [ReminderListGroup]
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]

    @State private var showingNewTask = false
    @State private var quickTitle = ""
    @State private var searchText = ""
    @State private var actions = TaskActionsViewModel()

    private var domainLists: [ReminderList] {
        lists
            .filter { $0.group?.name == "Work" }
            .sorted { lhs, rhs in
                let leftOrder = Int(lhs.sortOrder ?? "") ?? Int.max
                let rightOrder = Int(rhs.sortOrder ?? "") ?? Int.max
                if leftOrder != rightOrder { return leftOrder < rightOrder }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    private var domainTasks: [TaskItem] {
        tasks.filter { $0.reminderList?.group?.name == "Work" }
    }

    private var openTasks: [TaskItem] {
        domainTasks.filter { $0.isCompleted != true }
    }

    private var attentionTasks: [TaskItem] {
        openTasks
            .filter { task in
                guard let dueDate = task.dueDate else { return false }
                return task.isOverdue || Calendar.current.isDateInToday(dueDate)
            }
            .sorted { $0.safeDueDate < $1.safeDueDate }
    }

    private var upcomingGroups: [UpcomingGroup] {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        let horizon = calendar.date(byAdding: .day, value: 8, to: todayStart) ?? todayStart
        let grouped = Dictionary(
            grouping: openTasks.filter { task in
                guard let dueDate = task.dueDate else { return false }
                let start = calendar.startOfDay(for: dueDate)
                return start > todayStart && start < horizon
            }
        ) { calendar.startOfDay(for: $0.safeDueDate) }

        return grouped.keys.sorted().map { date in
            UpcomingGroup(
                date: date,
                tasks: grouped[date]?.sorted { $0.safeDueDate < $1.safeDueDate } ?? []
            )
        }
    }

    private var tomorrowTaskCount: Int {
        let calendar = Calendar.current
        return openTasks.filter { calendar.isDateInTomorrow($0.safeDueDate) }.count
    }

    private var completedTasks: [TaskItem] {
        domainTasks
            .filter { $0.isCompleted == true }
            .sorted {
                ($0.completionDate ?? $0.safeCreatedAt) > ($1.completionDate ?? $1.safeCreatedAt)
            }
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var searchResults: [TaskItem] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return domainTasks.filter { task in
            task.safeTitle.localizedCaseInsensitiveContains(needle)
                || task.safeDescription.localizedCaseInsensitiveContains(needle)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if isSearching {
                    searchSection
                } else {
                    quickCaptureSection
                    attentionSection
                    upcomingSection
                    listsSection
                    completedSection
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemGroupedBackground).opacity(0.4))
            .navigationTitle("Work")
            .searchable(text: $searchText, prompt: "Search Work Tasks")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewTask = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New Task")
                }
            }
            .sheet(isPresented: $showingNewTask) {
                NewTaskSheet()
            }
            .animation(.easeOut(duration: 0.2), value: actions.revision)
            .task {
                ensureWorkDomain()
            }
        }
    }

    @ViewBuilder
    private var searchSection: some View {
        Section {
            if searchResults.isEmpty {
                Text("No tasks match \"\(searchText)\".")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .listRowInsets(Self.rowInsets)
                    .listRowBackground(Color(uiColor: .systemBackground))
                    .listRowSeparator(.hidden)
            } else {
                ForEach(searchResults) { task in
                    taskRow(task)
                }
            }
        } header: {
            EditorialSectionHeader(title: "Search Results")
        }
    }

    private var quickCaptureSection: some View {
        Section {
            QuickCaptureView(
                title: $quickTitle,
                domainLabel: "Work",
                tomorrowCount: tomorrowTaskCount
            ) { title, destination in
                createQuickTask(title: title, destination: destination)
            }
            .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 18, trailing: 20))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func createQuickTask(title: String, destination: QuickCaptureDestination) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        let dueDate: Date?
        switch destination {
        case .today:
            dueDate = startOfToday
        case .tomorrow:
            dueDate = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday
        case .thought:
            dueDate = nil
        }
        let inbox = domainLists.first { $0.name == "Inbox" } ?? domainLists.first
        actions.createTask(title: trimmedTitle, dueDate: dueDate, list: inbox, in: modelContext)
        quickTitle = ""
    }

    @ViewBuilder
    private var attentionSection: some View {
        Section {
            if attentionTasks.isEmpty {
                Text("No immediate pressure. Your focus is clear.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .listRowInsets(Self.rowInsets)
                    .listRowBackground(Color(uiColor: .systemBackground))
                    .listRowSeparator(.hidden)
            } else {
                ForEach(attentionTasks.prefix(3)) { task in
                    taskRow(task)
                }
                if attentionTasks.count > 3 {
                    NavigationLink {
                        TaskCollectionView(
                            title: "Needs attention",
                            tasks: attentionTasks
                        )
                    } label: {
                        Text("View all \(attentionTasks.count) items")
                            .font(.subheadline.weight(.semibold))
                    }
                    .listRowInsets(Self.rowInsets)
                    .listRowBackground(Color(uiColor: .systemBackground))
                    .listRowSeparator(.hidden)
                }
            }
        } header: {
            EditorialSectionHeader(title: "Needs attention")
        }
    }

    @ViewBuilder
    private var upcomingSection: some View {
        if !upcomingGroups.isEmpty {
            Section {
                ForEach(upcomingGroups.prefix(2)) { group in
                    Text(group.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 2, trailing: 20))
                        .listRowBackground(Color(uiColor: .systemBackground))
                        .listRowSeparator(.hidden)
                    ForEach(group.tasks.prefix(2)) { task in
                        taskRow(task)
                    }
                    if group.tasks.count > 2 {
                        NavigationLink {
                            TaskCollectionView(
                                title: group.title,
                                tasks: group.tasks
                            )
                        } label: {
                            Text("See all \(group.tasks.count) on \(group.title)")
                                .font(.subheadline.weight(.semibold))
                        }
                        .listRowInsets(Self.rowInsets)
                        .listRowBackground(Color(uiColor: .systemBackground))
                        .listRowSeparator(.hidden)
                    }
                }
            } header: {
                EditorialSectionHeader(title: "Coming up")
            }
        }
    }

    @ViewBuilder
    private var listsSection: some View {
        Section {
            if domainLists.isEmpty {
                Text("No lists yet. Everything lives in Work until you need more structure.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .listRowInsets(Self.rowInsets)
                    .listRowBackground(Color(uiColor: .systemBackground))
                    .listRowSeparator(.hidden)
            } else {
                ForEach(domainLists) { list in
                    NavigationLink {
                        ListTasksView(list: list)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(Color.accentColor.opacity(0.8))
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(list.name)
                                    .font(.body.weight(.semibold))
                                Text("\(openTasks.filter { $0.reminderList?.persistentModelID == list.persistentModelID }.count) open")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(Self.rowInsets)
                    .listRowBackground(Color(uiColor: .systemBackground))
                    .listRowSeparator(.hidden)
                }
            }
        } header: {
            EditorialSectionHeader(title: "Organized by list")
        }
    }

    @ViewBuilder
    private var completedSection: some View {
        Section {
            if completedTasks.isEmpty {
                Text("Completed work will appear here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .listRowInsets(Self.rowInsets)
                    .listRowBackground(Color(uiColor: .systemBackground))
                    .listRowSeparator(.hidden)
            } else {
                ForEach(completedTasks.prefix(2)) { task in
                    taskRow(task)
                }
                if completedTasks.count > 2 {
                    NavigationLink {
                        TaskCollectionView(
                            title: "Completed",
                            tasks: completedTasks
                        )
                    } label: {
                        Text("See all \(completedTasks.count) completed")
                            .font(.subheadline.weight(.semibold))
                    }
                    .listRowInsets(Self.rowInsets)
                    .listRowBackground(Color(uiColor: .systemBackground))
                    .listRowSeparator(.hidden)
                }
            }
        } header: {
            EditorialSectionHeader(title: "Recently completed")
        }
    }

    private func taskRow(_ task: TaskItem) -> some View {
        TaskRowView(task: task)
            .taskActions(
                task: task,
                onToggle: { actions.toggleCompletion(for: task, in: modelContext) },
                onDelete: { actions.delete(task, in: modelContext) }
            )
            .listRowInsets(Self.rowInsets)
            .listRowBackground(Color(uiColor: .systemBackground))
            .listRowSeparator(.hidden)
    }

    private static let rowInsets = EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20)

    private func ensureWorkDomain() {
        let work: ReminderListGroup
        if let existing = groups.first(where: { $0.name == "Work" }) {
            work = existing
        } else {
            work = ReminderListGroup(name: "Work", sortOrder: "0")
            modelContext.insert(work)
        }

        if !work.listsArray.contains(where: { $0.name == "Inbox" }) {
            let inbox = ReminderList(name: "Inbox", sortOrder: "0", group: work)
            work.lists = (work.lists ?? []) + [inbox]
        }
        let workInbox = work.listsArray.first { $0.name == "Inbox" }

        for group in groups where group.persistentModelID != work.persistentModelID {
            fold(group, into: work, workInbox: workInbox)
            modelContext.delete(group)
        }

        try? modelContext.save()
    }

    private func fold(_ group: ReminderListGroup, into work: ReminderListGroup, workInbox: ReminderList?) {
        for list in group.listsArray {
            if list.name == "Inbox", let workInbox, list.persistentModelID != workInbox.persistentModelID {
                for task in list.remindersArray {
                    task.reminderList = workInbox
                }
                modelContext.delete(list)
            } else {
                list.group = work
            }
        }
    }
}

private struct UpcomingGroup: Identifiable {
    let date: Date
    let tasks: [TaskItem]

    var id: Date { date }

    var title: String {
        if Calendar.current.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}

struct TaskCollectionView: View {
    let title: String
    let tasks: [TaskItem]

    @Environment(\.modelContext) private var modelContext
    @State private var actions = TaskActionsViewModel()

    var body: some View {
        List {
            if tasks.isEmpty {
                Text("Nothing here yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(tasks) { task in
                    TaskRowView(task: task)
                        .taskActions(
                            task: task,
                            onToggle: { actions.toggleCompletion(for: task, in: modelContext) },
                            onDelete: { actions.delete(task, in: modelContext) }
                        )
                        .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
                        .listRowBackground(Color(uiColor: .systemBackground))
                        .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .systemGroupedBackground).opacity(0.4))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .animation(.easeOut(duration: 0.2), value: actions.revision)
    }
}

struct ListTasksView: View {
    let list: ReminderList

    @Environment(\.modelContext) private var modelContext
    @Query private var tasks: [TaskItem]
    @State private var actions = TaskActionsViewModel()

    private var listTasks: [TaskItem] {
        tasks
            .filter { $0.reminderList?.persistentModelID == list.persistentModelID }
            .sorted { $0.safeCreatedAt > $1.safeCreatedAt }
    }

    private var openTasks: [TaskItem] {
        listTasks.filter { $0.isCompleted != true }
    }

    private var completedTasks: [TaskItem] {
        listTasks.filter { $0.isCompleted == true }
    }

    var body: some View {
        List {
            Section {
                if openTasks.isEmpty {
                    Text("No open tasks in this list.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(openTasks) { task in
                        TaskRowView(task: task)
                            .taskActions(
                                task: task,
                                onToggle: { actions.toggleCompletion(for: task, in: modelContext) },
                                onDelete: { actions.delete(task, in: modelContext) }
                            )
                            .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
                            .listRowBackground(Color(uiColor: .systemBackground))
                            .listRowSeparator(.hidden)
                    }
                }
            } header: {
                EditorialSectionHeader(title: "Tasks")
            }

            if !completedTasks.isEmpty {
                Section {
                    ForEach(completedTasks) { task in
                        TaskRowView(task: task)
                            .taskActions(
                                task: task,
                                onToggle: { actions.toggleCompletion(for: task, in: modelContext) },
                                onDelete: { actions.delete(task, in: modelContext) }
                            )
                            .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
                            .listRowBackground(Color(uiColor: .systemBackground))
                            .listRowSeparator(.hidden)
                    }
                } header: {
                    EditorialSectionHeader(title: "Completed")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .systemGroupedBackground).opacity(0.4))
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .animation(.easeOut(duration: 0.2), value: actions.revision)
    }
}
