import Foundation

/// Week or month, for the Stats screen.
nonisolated enum StatsPeriod: String, CaseIterable, Identifiable, Sendable {
    case week, month

    var id: Self { self }

    var title: String {
        switch self {
        case .week: "Week"
        case .month: "Month"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .week: .weekOfYear
        case .month: .month
        }
    }
}

/// The parts of a saved session that the totals use.
nonisolated struct SessionStat: Sendable, Equatable {
    var date: Date
    /// Metres.
    var distance: Double
    /// Seconds, without pauses.
    var movingTime: Double
    /// Metres.
    var elevationGain: Double
}

/// One day in the chart.
nonisolated struct StatsDay: Identifiable, Sendable, Equatable {
    let date: Date
    var distance: Double = 0
    var sessions: Int = 0
    var id: Date { date }
}

/// Totals for one week or month, and the distance for each day in it.
nonisolated struct StatsSummary: Sendable, Equatable {
    let interval: DateInterval
    var distance: Double = 0
    var movingTime: Double = 0
    var elevationGain: Double = 0
    var count = 0
    var days: [StatsDay] = []
}

nonisolated enum StatsCalculator {
    /// The week or month that contains `date`. Weeks start on the calendar's first weekday.
    static func interval(of period: StatsPeriod, containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: period.component, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 86_400)
    }

    /// The same point one period earlier (`by: -1`) or later (`by: 1`).
    static func shift(_ date: Date, by value: Int, period: StatsPeriod, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: period.component, value: value, to: date) ?? date
    }

    static func summary(
        of sessions: [SessionStat],
        period: StatsPeriod,
        containing date: Date,
        calendar: Calendar = .current
    ) -> StatsSummary {
        let interval = interval(of: period, containing: date, calendar: calendar)
        var summary = StatsSummary(interval: interval)

        var day = interval.start
        while day < interval.end {
            summary.days.append(StatsDay(date: day))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        for session in sessions where session.date >= interval.start && session.date < interval.end {
            summary.distance += session.distance
            summary.movingTime += session.movingTime
            summary.elevationGain += session.elevationGain
            summary.count += 1
            let start = calendar.startOfDay(for: session.date)
            if let index = summary.days.firstIndex(where: { $0.date == start }) {
                summary.days[index].distance += session.distance
                summary.days[index].sessions += 1
            }
        }
        return summary
    }
}
