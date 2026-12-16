import Foundation
import SwiftData

/// Canonical names the app keys off.
///
/// The locked-group flag and bucket link are derived from these strings rather than
/// persisted because the CloudKit production schema for `ReminderListGroup` and
/// `ReminderList` is sealed. `reconcileLockedAreas(in:)` runs on every launch and
/// guarantees one Work group exists with one Inbox list; every other group is legacy
/// data folded into Work with its lists and tasks preserved.
enum AreaNames {
    static let work = "Work"
    static let inbox = "Inbox"
}

// MARK: - One-time migration: global Inbox → first group's bucket

@MainActor
func migrateGlobalInboxToFirstGroup(
    in modelContext: ModelContext,
    defaults: UserDefaults = .standard
) {
    let key = "did_migrate_global_inbox_to_first_group_v2"
    guard !defaults.bool(forKey: key) else { return }

    let allLists = (try? modelContext.fetch(FetchDescriptor<ReminderList>())) ?? []
    let globalInbox = allLists.first { $0.group == nil && $0.name == AreaNames.inbox }
    var groups = orderedGroups(in: modelContext)
    let firstGroup: ReminderListGroup

    if let existing = groups.first {
        firstGroup = existing
    } else if let globalInbox {
        let work = ReminderListGroup(name: AreaNames.work)
        modelContext.insert(work)
        work.assignInitialSortOrder(in: modelContext)
        globalInbox.group = work
        firstGroup = work
    } else {
        firstGroup = seedDefaultAreas(in: modelContext)[0]
    }

    if let globalInbox, globalInbox.persistentModelID != firstGroup.inboxBucket?.persistentModelID {
        if let existingBucket = firstGroup.inboxBucket {
            for task in globalInbox.remindersArray {
                task.reminderList = existingBucket
            }
            modelContext.delete(globalInbox)
        } else {
            globalInbox.group = firstGroup
        }
    }

    for list in allLists where list.group == nil && list.persistentModelID != globalInbox?.persistentModelID {
        list.group = firstGroup
    }

    do {
        try modelContext.save()
        defaults.set(true, forKey: key)
    } catch {
        modelContext.rollback()
    }
}

@MainActor
func orderedGroups(in modelContext: ModelContext) -> [ReminderListGroup] {
    let descriptor = FetchDescriptor<ReminderListGroup>(sortBy: [
        SortDescriptor(\.sortOrder),
        SortDescriptor(\.createdAt)
    ])
    return (try? modelContext.fetch(descriptor)) ?? []
}

@MainActor
@discardableResult
func makeBucket(for group: ReminderListGroup, in modelContext: ModelContext) -> ReminderList {
    let bucket = ReminderList(name: AreaNames.inbox)
    bucket.group = group
    bucket.assignInitialSortOrder(in: modelContext)
    modelContext.insert(bucket)
    return bucket
}

// MARK: - Canonical area seeding (Work only)

@MainActor
@discardableResult
func seedDefaultAreas(in context: ModelContext) -> [ReminderListGroup] {
    let groupDescriptor = FetchDescriptor<ReminderListGroup>()
    let existing = (try? context.fetch(groupDescriptor)) ?? []
    if !existing.isEmpty {
        reconcileLockedAreas(in: context)
        return orderedGroups(in: context)
    }

    let work = ReminderListGroup(name: AreaNames.work, sortOrder: "a")
    context.insert(work)
    let workBucket = ReminderList(name: AreaNames.inbox)
    workBucket.group = work
    workBucket.assignInitialSortOrder(in: context)
    context.insert(workBucket)

    try? context.save()
    return [work]
}

// MARK: - Locked-area state

struct LockedAreaState {
    var work: ReminderListGroup
}

// MARK: - Recurring locked-area reconciler

/// Ensures one Work group exists with one Inbox bucket, and that every list/task is filed.
/// Any other group is legacy data folded into Work. No task is deleted or reset.
@MainActor
@discardableResult
func reconcileLockedAreas(in modelContext: ModelContext) -> LockedAreaState? {
    let state = resolveLockedAreas(in: modelContext)
    guard let work = state?.work else { return nil }

    foldExtraGroups(into: work, in: modelContext)

    if work.inboxBucket == nil {
        makeBucket(for: work, in: modelContext)
    }

    if let workBucket = work.inboxBucket {
        let workInboxDuplicates = Array(work.listsArray).filter {
            $0.name == AreaNames.inbox && $0.persistentModelID != workBucket.persistentModelID
        }
        for list in workInboxDuplicates {
            for task in Array(list.remindersArray) {
                task.reminderList = workBucket
            }
            modelContext.delete(list)
        }
    }

    if let workBucket = work.inboxBucket {
        let orphanListDescriptor = FetchDescriptor<ReminderList>(predicate: #Predicate { $0.group == nil })
        let orphanLists = (try? modelContext.fetch(orphanListDescriptor)) ?? []
        for list in orphanLists {
            if list.name == AreaNames.inbox, list.persistentModelID != workBucket.persistentModelID {
                for task in Array(list.remindersArray) {
                    task.reminderList = workBucket
                }
                modelContext.delete(list)
            } else {
                list.group = work
            }
        }

        let orphanDescriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.reminderList == nil })
        let orphans = (try? modelContext.fetch(orphanDescriptor)) ?? []
        for task in orphans {
            task.reminderList = workBucket
        }
    }

    backfillListSortOrders(in: modelContext)

    do {
        try modelContext.save()
    } catch {
        modelContext.rollback()
    }
    return state
}

@MainActor
private func foldExtraGroups(
    into work: ReminderListGroup,
    in modelContext: ModelContext
) {
    let extras = orderedGroups(in: modelContext).filter {
        $0.persistentModelID != work.persistentModelID
    }
    guard !extras.isEmpty else { return }

    let workBucket = work.inboxBucket ?? makeBucket(for: work, in: modelContext)

    for extra in extras {
        let listsToProcess = Array(extra.listsArray)
        for list in listsToProcess {
            if list.name == AreaNames.inbox {
                let tasks = Array(list.remindersArray)
                for task in tasks {
                    task.reminderList = workBucket
                }
                modelContext.delete(list)
            } else {
                list.group = work
            }
        }
        modelContext.delete(extra)
    }
}

@MainActor
private func resolveLockedAreas(in modelContext: ModelContext) -> LockedAreaState? {
    let groups = orderedGroups(in: modelContext)

    let work: ReminderListGroup
    if let named = groups.first(where: { $0.name == AreaNames.work }) {
        work = named
    } else if let first = groups.first {
        work = first
    } else {
        work = ReminderListGroup(name: AreaNames.work)
        modelContext.insert(work)
        work.assignInitialSortOrder(in: modelContext)
    }
    work.name = AreaNames.work
    work.sortOrder = "a"

    return LockedAreaState(work: work)
}

// MARK: - Capture resolution

@MainActor
@discardableResult
func resolveAreaBucket(
    for areaID: ReminderListGroup.ID?,
    in modelContext: ModelContext
) -> ReminderList {
    if let areas = reconcileLockedAreas(in: modelContext) {
        if let areaID, areas.work.persistentModelID == areaID, areas.work.isLocked {
            return areas.work.inboxBucket ?? makeBucket(for: areas.work, in: modelContext)
        }
        return areas.work.inboxBucket ?? makeBucket(for: areas.work, in: modelContext)
    }

    _ = seedDefaultAreas(in: modelContext)
    _ = reconcileLockedAreas(in: modelContext)
    if let work = orderedGroups(in: modelContext).first(where: { $0.name == AreaNames.work && $0.isLocked }) {
        return work.inboxBucket ?? makeBucket(for: work, in: modelContext)
    }
    let work = ReminderListGroup(name: AreaNames.work)
    modelContext.insert(work)
    work.assignInitialSortOrder(in: modelContext)
    return makeBucket(for: work, in: modelContext)
}
