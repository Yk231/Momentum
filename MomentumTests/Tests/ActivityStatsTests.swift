import Testing
import Foundation
@testable import VivaLift

struct ActivityStatsTests {
    let calendar = ActivityStats.sundayFirstCalendar
    let today = ActivityStats.sundayFirstCalendar.startOfDay(for: .now)

    private func day(_ offset: Int, hour: Int = 12) -> Date {
        let base = calendar.date(byAdding: .day, value: offset, to: today)!
        return calendar.date(byAdding: .hour, value: hour, to: base)!
    }

    @Test func streakCountsConsecutiveDaysEndingToday() {
        let stats = ActivityStats(dates: [day(0), day(-1), day(-2), day(-4)], calendar: calendar)
        #expect(stats.currentStreak(asOf: day(0)) == 3)
    }

    @Test func streakSurvivesWhenTodayNotLoggedYet() {
        let stats = ActivityStats(dates: [day(-1), day(-2)], calendar: calendar)
        #expect(stats.currentStreak(asOf: day(0)) == 2)
    }

    @Test func streakBreaksAfterMissedDay() {
        let stats = ActivityStats(dates: [day(-2), day(-3)], calendar: calendar)
        #expect(stats.currentStreak(asOf: day(0)) == 0)
    }

    @Test func multipleLogsOnSameDayCountOnce() {
        let stats = ActivityStats(dates: [day(0, hour: 8), day(0, hour: 20)], calendar: calendar)
        #expect(stats.currentStreak(asOf: day(0)) == 1)
    }

    @Test func weekRunsSundayToSaturday() {
        let stats = ActivityStats(dates: [], calendar: calendar)
        let week = stats.week(containing: day(0))
        #expect(week.count == 7)
        #expect(calendar.component(.weekday, from: week[0]) == 1) // Sunday
        #expect(calendar.component(.weekday, from: week[6]) == 7) // Saturday
    }
}
