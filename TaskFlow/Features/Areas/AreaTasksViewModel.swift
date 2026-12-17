import SwiftUI
import SwiftData

enum AreaTaskFilter: String, CaseIterable, Identifiable {
    case today
    case upcoming
    case someday
    case completed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Today"
        case .upcoming: return "Upcoming"
        case .someday: return "Someday"
        case .completed: return "Completed"
        }
    }
}

/// The flat task list behind the Work tab.
///
/// Every incomplete work task is shown, dated or not, newest created first.
@MainActor
@Observable
final class AreaTasksViewModel {
    private let modelContext: ModelContext
    let areaName: String

    private var allGroups: [ReminderListGroup] = []
    private var allLists: [ReminderList] = []
    private var allTasks: [TaskItem] = []

    private(set) var area: ReminderListGroup?
    private(set) var tasks: [TaskItem] = []
    private(set) var todayTasks: [TaskItem] = []
    private(set) var upcomingTasks: [TaskItem] = []
    private(set) var somedayTasks: [TaskItem] = []
    private(set) var completedTasks: [TaskItem] = []
    private(set) var selectedFilter: AreaTaskFilter = .today
    private(set) var pendingUndo: CompletionUndo?

    private var undoToken = UUID()

    init(modelContext: ModelContext, areaName: String) {
        self.modelContext = modelContext
        self.areaName = areaName
    }

    // MARK: - Update Entry Point

    func update(
        groups: [ReminderListGroup],
        lists: [ReminderList],
        allTasks: [TaskItem],
        now: Date = Date()
    ) {
        self.allGroups = groups
        self.allLists = lists
        self.allTasks = allTasks

        guard let area = groups.first(where: { $0.name == areaName }) else {
            self.area = nil
            tasks = []
            todayTasks = []
            upcomingTasks = []
            somedayTasks = []
            completedTasks = []
            return
        }
        self.area = area

        let areaListIDs = Set(
            lists
                .filter { $0.group?.persistentModelID == area.persistentModelID }
                .map(\.persistentModelID)
        )

        let filteredByArea = allTasks.filter { task in
            let isPendingUndo = pendingUndo?.id == task.persistentModelID
            if isPendingUndo { return true }
            guard let listID = task.reminderList?.persistentModelID else { return false }
            return areaListIDs.contains(listID)
        }

        let todayStart = Calendar.current.startOfDay(for: now)
        let activeTasks = filteredByArea.filter { ($0.isCompleted ?? false) == false || pendingUndo?.id == $0.persistentModelID }

        // Today: overdue incomplete + due today (incomplete). Exclude completed.
        todayTasks = activeTasks
            .filter { isDueTodayOrOverdue($0, now: now, todayStart: todayStart) }
            .sorted { lhs, rhs in
                let lOverdue = isOverdue(lhs, now: now, todayStart: todayStart)
                let rOverdue = isOverdue(rhs, now: now, todayStart: todayStart)
                if lOverdue != rOverdue { return lOverdue && !rOverdue }
                let lhsDate = lhs.dueDate ?? .distantFuture
                let rhsDate = rhs.dueDate ?? .distantFuture
                if lhsDate != rhsDate { return lhsDate < rhsDate }
                let lhsCreated = lhs.createdAt ?? .distantPast
                let rhsCreated = rhs.createdAt ?? .distantPast
                if lhsCreated != rhsCreated { return lhsCreated < rhsCreated }
                return (lhs.taskId ?? "") < (rhs.taskId ?? "")
            }

        // Upcoming: incomplete tasks with a due date after today. Exclude overdue, today, no date, completed.
        upcomingTasks = activeTasks
            .filter { isUpcoming($0, now: now, todayStart: todayStart) }
            .sorted { lhs, rhs in
                let lhsDate = lhs.dueDate ?? .distantFuture
                let rhsDate = rhs.dueDate ?? .distantFuture
                if lhsDate != rhsDate { return lhsDate < rhsDate }
                let lhsCreated = lhs.createdAt ?? .distantPast
                let rhsCreated = rhs.createdAt ?? .distantPast
                if lhsCreated != rhsCreated { return lhsCreated < rhsCreated }
                return (lhs.taskId ?? "") < (rhs.taskId ?? "")
            }

        // Someday: incomplete tasks without a due date.
        somedayTasks = activeTasks
            .filter { $0.dueDate == nil }
            .sorted { lhs, rhs in
                let lhsDate = lhs.createdAt ?? .distantPast
                let rhsDate = rhs.createdAt ?? .distantPast
                if lhsDate != rhsDate { return lhsDate > rhsDate }
                return (lhs.taskId ?? "") < (rhs.taskId ?? "")
            }

        // Completed: tasks marked completed regardless of previous due date.
        completedTasks = filteredByArea
            .filter { ($0.isCompleted ?? false) == true }
            .sorted { lhs, rhs in
                let lhsDate = lhs.completionDate ?? lhs.createdAt ?? .distantPast
                let rhsDate = rhs.completionDate ?? rhs.createdAt ?? .distantPast
                if lhsDate != rhsDate { return lhsDate > rhsDate }
                return (lhs.taskId ?? "") < (rhs.taskId ?? "")
            }

        // Back-compat: tasks list used by some UI; keep as all active in default sense (not required). We'll set to empty to avoid misuse.
        tasks = []
    }

    func selectFilter(_ filter: AreaTaskFilter) {
        guard selectedFilter != filter else { return }
        selectedFilter = filter
    }

    func filteredTasks(now: Date = Date()) -> [TaskItem] {
        switch selectedFilter {
        case .today:
            return todayTasks
        case .upcoming:
            return upcomingTasks
        case .someday:
            return somedayTasks
        case .completed:
            return completedTasks
        }
    }

    private func isDueTodayOrOverdue(_ task: TaskItem, now: Date, todayStart: Date) -> Bool {
        guard !(task.isCompleted ?? false), let dueDate = task.dueDate else { return false }
        if task.hasTime == true {
            return Calendar.current.isDate(dueDate, inSameDayAs: now) || dueDate < now
        }
        let dueStart = Calendar.current.startOfDay(for: dueDate)
        return dueStart == todayStart || dueStart < todayStart
    }

    private func isOverdue(_ task: TaskItem, now: Date, todayStart: Date) -> Bool {
        guard !(task.isCompleted ?? false), let dueDate = task.dueDate else { return false }
        if task.hasTime == true {
            return dueDate < now
        }
        return Calendar.current.startOfDay(for: dueDate) < todayStart
    }

    private func isUpcoming(_ task: TaskItem, now: Date, todayStart: Date) -> Bool {
        guard !(task.isCompleted ?? false), let dueDate = task.dueDate else { return false }
        if task.hasTime == true {
            return !Calendar.current.isDate(dueDate, inSameDayAs: now) && dueDate >= now
        }
        return Calendar.current.startOfDay(for: dueDate) > todayStart
    }

    // MARK: - Mutations

    /// Recomputes after a save. `@Model` equality is identity-based, so a property-only change
    /// such as `isCompleted` never triggers the view's `onChange`.
    private func recompute() {
        update(groups: allGroups, lists: allLists, allTasks: allTasks)
    }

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

    // MARK: - Scheduling

    /// Applies a schedule preset without touching any other task property. The context menu
    /// delegates here so date changes follow the same save/notification path as list details.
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

    /// Commits the date picked by the "Choose Date…" sheet.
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
        // A deleted model remains in the snapshot until the view's `@Query` refreshes, so drop
        // it first or `recompute` puts the row straight back.
        allTasks.removeAll { $0.persistentModelID == task.persistentModelID }
        recompute()
    }

    @discardableResult
    func createTask(title: String) -> TaskItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let targetList = area?.inboxBucket ?? allLists.first(where: {
            $0.group?.persistentModelID == area?.persistentModelID
        }) else { return nil }

        let task = TaskItem(taskTitle: trimmed)
        task.createdAt = Date()
        task.reminderList = targetList
        let siblings = allTasks.filter { $0.reminderList?.persistentModelID == targetList.persistentModelID }
        task.sortOrder = nextSortOrder(for: siblings)
        modelContext.insert(task)
        try? modelContext.save()
        BadgeService.update(modelContext: modelContext)
        allTasks.insert(task, at: 0)
        recompute()
        return task
    }
}
