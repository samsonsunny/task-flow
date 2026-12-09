import SwiftUI
import SwiftData

/// Cross-domain task search.
///
/// Finds incomplete tasks from both domains whose title or notes contain the query, then
/// groups the matches by their list's domain. Views own `@Query`; this class only filters
/// the supplied snapshot and performs the same save/notification mutations as the domain tabs.
@MainActor
@Observable
final class SearchViewModel {
    private let modelContext: ModelContext

    private var groups: [ReminderListGroup] = []
    private var lists: [ReminderList] = []
    private var allTasks: [TaskItem] = []
    private var currentQuery = ""

    private(set) var workResults: [TaskItem] = []
    private(set) var homeResults: [TaskItem] = []
    private(set) var pendingUndo: CompletionUndo?

    private var undoToken = UUID()

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    var normalizedQuery: String {
        currentQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasQuery: Bool {
        !normalizedQuery.isEmpty
    }

    var resultCount: Int {
        workResults.count + homeResults.count
    }

    // MARK: - Update Entry Point

    func update(
        groups: [ReminderListGroup],
        lists: [ReminderList],
        allTasks: [TaskItem],
        query: String
    ) {
        self.groups = groups
        self.lists = lists
        self.allTasks = allTasks
        currentQuery = query

        let needle = normalizedQuery
        guard !needle.isEmpty else {
            workResults = []
            homeResults = []
            return
        }

        let matches = allTasks
            .filter { task in
                let isPendingUndo = pendingUndo?.id == task.persistentModelID
                guard task.isCompleted != true || isPendingUndo else { return false }
                let title = task.taskTitle ?? ""
                let notes = task.taskDescription ?? ""
                return title.localizedCaseInsensitiveContains(needle)
                    || notes.localizedCaseInsensitiveContains(needle)
            }
            .sorted { lhs, rhs in
                let lhsDate = lhs.createdAt ?? .distantPast
                let rhsDate = rhs.createdAt ?? .distantPast
                if lhsDate != rhsDate { return lhsDate > rhsDate }
                return (lhs.taskId ?? "") < (rhs.taskId ?? "")
            }

        workResults = matches.filter { domain(of: $0) == .work }
        homeResults = matches.filter { domain(of: $0) == .home }
    }

    private enum Domain {
        case work
        case home
    }

    private func domain(of task: TaskItem) -> Domain {
        let name = task.reminderList?.group?.name
        return (name == AreaNames.personal || name == "Home") ? .home : .work
    }

    /// Recomputes after a save. `@Model` equality is identity-based, so a property-only
    /// change such as `isCompleted` never triggers the view's `onChange`.
    private func recompute() {
        update(groups: groups, lists: lists, allTasks: allTasks, query: currentQuery)
    }

    // MARK: - Mutations

    func toggleCompletion(for task: TaskItem) {
        let next = !(task.isCompleted ?? false)
        if next {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            pendingUndo = CompletionUndo(task: task)
            scheduleUndoDismissal()
        } else {
            if pendingUndo?.id == task.persistentModelID {
                pendingUndo = nil
                undoToken = UUID()
            }
            if task.safeHasTime {
                NotificationService.shared.schedule(for: task)
            }
        }
        task.isCompleted = next
        task.completionDate = next ? Date() : nil
        if next, let taskId = task.taskId {
            NotificationService.shared.cancel(taskId: taskId)
        }
        try? modelContext.save()
        BadgeService.update(modelContext: modelContext)
        recompute()
    }

    func undoCompletion() {
        guard let pending = pendingUndo else { return }
        pendingUndo = nil
        undoToken = UUID()

        let task = pending.task
        task.isCompleted = false
        task.completionDate = nil
        if task.safeHasTime {
            NotificationService.shared.schedule(for: task)
        }
        try? modelContext.save()
        BadgeService.update(modelContext: modelContext)
        recompute()
    }

    private func scheduleUndoDismissal() {
        let token = UUID()
        undoToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.undoToken == token else { return }
            self.pendingUndo = nil
            self.recompute()
        }
    }

    func rescheduleTask(_ task: TaskItem, to action: DueDateAction) {
        guard action != .custom else { return }
        if let taskId = task.taskId {
            NotificationService.shared.cancel(taskId: taskId)
        }
        let calendar = Calendar.current
        let now = Date()
        switch action {
        case .none:
            task.dueDate = nil
        case .today:
            task.dueDate = calendar.startOfDay(for: now)
        case .tomorrow:
            task.dueDate = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        case .thisWeekend:
            task.dueDate = ReminderSegmentViewModel.nextSaturday(from: now)
        case .nextWeek:
            task.dueDate = ReminderSegmentViewModel.nextMonday(from: now)
        case .custom:
            break
        }
        try? modelContext.save()
        BadgeService.update(modelContext: modelContext)
        recompute()
    }

    func scheduleTask(_ task: TaskItem, dueDate: Date?, hasTime: Bool) {
        if let taskId = task.taskId {
            NotificationService.shared.cancel(taskId: taskId)
        }
        if let date = dueDate {
            if hasTime {
                task.dueDate = date
                task.hasTime = true
                NotificationService.shared.schedule(for: task)
            } else {
                task.dueDate = Calendar.current.startOfDay(for: date)
                task.hasTime = false
            }
        } else {
            task.dueDate = nil
        }
        try? modelContext.save()
        BadgeService.update(modelContext: modelContext)
        recompute()
    }

    func delete(_ task: TaskItem) {
        if let taskId = task.taskId {
            NotificationService.shared.cancel(taskId: taskId)
        }
        modelContext.delete(task)
        try? modelContext.save()
        BadgeService.update(modelContext: modelContext)
        allTasks.removeAll { $0.persistentModelID == task.persistentModelID }
        recompute()
    }
}
