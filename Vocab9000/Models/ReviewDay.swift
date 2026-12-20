import Foundation
import SwiftData

/// One calendar day of study activity, used for streaks, daily goals, and the heatmap.
@Model
final class ReviewDay {
    var dayKey: String = ""
    var dayStart: Date = Date()
    var reviewCount: Int = 0
    var newCount: Int = 0

    init(dayStart: Date, reviewCount: Int = 0, newCount: Int = 0, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: dayStart)
        self.dayStart = start
        self.dayKey = Self.key(for: start, calendar: calendar)
        self.reviewCount = reviewCount
        self.newCount = newCount
    }

    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
