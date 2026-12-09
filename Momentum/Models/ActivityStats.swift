import Foundation

/// Pure logic for the week strip and streak — no SwiftUI, so it's easy to unit test.
struct ActivityStats {
    /// Gregorian calendar with weeks starting on Sunday, regardless of the user's locale.
    static var sundayFirstCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        calendar.timeZone = .current
        return calendar
    }

    let calendar: Calendar
    /// Start-of-day dates on which the user logged anything.
    let loggedDays: Set<Date>

    init(dates: [Date], calendar: Calendar = ActivityStats.sundayFirstCalendar) {
        self.calendar = calendar
        self.loggedDays = Set(dates.map { calendar.startOfDay(for: $0) })
    }

    func isLogged(_ day: Date) -> Bool {
        loggedDays.contains(calendar.startOfDay(for: day))
    }

    /// The 7 days (Sunday → Saturday) of the week containing `date`.
    func week(containing date: Date = .now) -> [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// Consecutive logged days ending today. If today isn't logged yet, the streak
    /// still counts through yesterday so it doesn't look "broken" first thing in the morning.
    func currentStreak(asOf date: Date = .now) -> Int {
        var day = calendar.startOfDay(for: date)
        if !loggedDays.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }

        var count = 0
        while loggedDays.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}
