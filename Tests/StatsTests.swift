import Foundation
import Testing
@testable import HikApp

@Suite("Stats")
struct StatsTests {
    /// Weeks start on Monday, in UTC, so the tests don't depend on the simulator's region.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ day: Int, _ month: Int = 12, hour: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func stat(_ day: Int, _ month: Int = 12, km: Double, minutes: Double = 60, gain: Double = 50) -> SessionStat {
        SessionStat(date: date(day, month), distance: km * 1_000, movingTime: minutes * 60, elevationGain: gain)
    }

    @Test func weekTotalsOnlyCountThatWeek() {
        // Week of Monday 14 Dec to Sunday 20 Dec 2026.
        let sessions = [stat(13, km: 9), stat(14, km: 3), stat(16, km: 2.5), stat(20, km: 4), stat(21, km: 7)]
        let summary = StatsCalculator.summary(of: sessions, period: .week, containing: date(17), calendar: calendar)
        #expect(summary.count == 3)
        #expect(summary.distance == 9_500)
        #expect(summary.movingTime == 3 * 3_600)
        #expect(summary.elevationGain == 150)
        #expect(summary.days.count == 7)
        #expect(summary.days.first?.date == date(14, hour: 0))
    }

    @Test func daysAddUpSessionsOnTheSameDay() {
        let sessions = [stat(16, km: 2), stat(16, km: 1.5)]
        let summary = StatsCalculator.summary(of: sessions, period: .week, containing: date(16), calendar: calendar)
        let day = summary.days.first { $0.date == date(16, hour: 0) }
        #expect(day?.distance == 3_500)
        #expect(day?.sessions == 2)
        #expect(summary.days.filter { $0.distance > 0 }.count == 1)
    }

    @Test func monthHasOneBarPerDay() {
        let sessions = [stat(1, km: 1), stat(31, km: 2), stat(30, 11, km: 5)]
        let summary = StatsCalculator.summary(of: sessions, period: .month, containing: date(19), calendar: calendar)
        #expect(summary.days.count == 31)
        #expect(summary.count == 2)
        #expect(summary.distance == 3_000)
    }

    @Test func emptyPeriodHasZeroTotals() {
        let summary = StatsCalculator.summary(of: [], period: .month, containing: date(5, 2), calendar: calendar)
        #expect(summary.count == 0)
        #expect(summary.distance == 0)
        #expect(summary.days.count == 28)
    }

    @Test func shiftMovesOnePeriod() {
        let lastWeek = StatsCalculator.shift(date(17), by: -1, period: .week, calendar: calendar)
        #expect(lastWeek == date(10))
        let lastMonth = StatsCalculator.shift(date(17), by: -1, period: .month, calendar: calendar)
        #expect(lastMonth == date(17, 11))
    }
}
