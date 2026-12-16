import SwiftUI
import SwiftData

@Observable
final class AppState {
    private(set) var mutationCount: Int = 0
    var pendingCaptureDate: Date?
    private(set) var hasAutoFocusedOnce = false
    private(set) var pendingCaptureFocus = false
    private(set) var todayResetRequestID = 0
    private(set) var scrollToTopRequestIDs: [String: Int] = [:]

    /// The Work group currently being browsed. Session-scoped.
    private(set) var selectedAreaID: ReminderListGroup.ID?
    private(set) var areas: [ReminderListGroup] = []

    var selectedArea: ReminderListGroup? {
        guard let selectedAreaID else { return areas.first }
        return areas.first { $0.persistentModelID == selectedAreaID } ?? areas.first
    }

    func updateAreas(_ groups: [ReminderListGroup]) {
        let ordered = groups.filter { $0.isLocked && $0.name == AreaNames.work }
        let ids = Set(ordered.map(\.persistentModelID))
        areas = ordered
        guard let selectedAreaID, ids.contains(selectedAreaID) else {
            self.selectedAreaID = ordered.first?.persistentModelID
            return
        }
    }

    func selectArea(_ group: ReminderListGroup) {
        guard areas.contains(where: { $0.persistentModelID == group.persistentModelID }) else { return }
        selectedAreaID = group.persistentModelID
    }

    func selectArea(id: ReminderListGroup.ID?) {
        guard let id, areas.contains(where: { $0.persistentModelID == id }) else { return }
        selectedAreaID = id
    }

    private static let _currentDate: Date = {
        for arg in ProcessInfo.processInfo.arguments {
            let prefix = "UITEST_FIXED_NOW_"
            if arg.hasPrefix(prefix) {
                let dateStr = String(arg.dropFirst(prefix.count))
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy_MM_dd"
                return formatter.date(from: dateStr) ?? Date()
            }
        }
        return Date()
    }()

    let currentDate: Date

    init() {
        self.currentDate = AppState._currentDate
    }

    func notifyMutation() {
        mutationCount += 1
    }

    func requestTodayReset() {
        todayResetRequestID += 1
    }

    func requestScrollToTop(id: String) {
        scrollToTopRequestIDs[id, default: 0] += 1
    }

    func markAutoFocusedOnce() {
        hasAutoFocusedOnce = true
    }

    func requestCaptureFocus() {
        pendingCaptureFocus = true
    }

    @discardableResult
    func consumeCaptureFocus() -> Bool {
        let wasPending = pendingCaptureFocus
        pendingCaptureFocus = false
        return wasPending
    }
}
