import Foundation

@Observable
final class AppState {
    let currentDate: Date

    init() {
        self.currentDate = Self.fixedCurrentDate()
    }

    private static func fixedCurrentDate() -> Date {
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
    }
}
