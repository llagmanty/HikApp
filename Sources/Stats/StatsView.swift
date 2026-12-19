import Charts
import SwiftData
import SwiftUI

extension Session {
    var stat: SessionStat {
        SessionStat(date: startDate, distance: distance, movingTime: movingTime, elevationGain: elevationGain)
    }
}

/// Week and month totals, with distance per day.
struct StatsView: View {
    @Query(sort: \Session.startDate) private var sessions: [Session]
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @Environment(\.dismiss) private var dismiss
    @State private var period: StatsPeriod = .week
    @State private var anchor = Date()

    private var summary: StatsSummary {
        StatsCalculator.summary(of: sessions.map(\.stat), period: period, containing: anchor)
    }

    var body: some View {
        let summary = summary
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Period", selection: $period) {
                        ForEach(StatsPeriod.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    periodHeader(summary.interval)
                    totals(summary)
                    chartCard(summary)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .topoBackground(opacity: 0.25)
            .navigationTitle("Stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: period) { anchor = Date() }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.statsPeriod) { _, value in period = value }
        #endif
    }

    // MARK: - Period

    private func periodHeader(_ interval: DateInterval) -> some View {
        let isCurrent = interval.contains(Date())
        return HStack {
            Button("Previous \(period.title.lowercased())", systemImage: "chevron.left") {
                anchor = StatsCalculator.shift(anchor, by: -1, period: period)
            }
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)

            Spacer()

            VStack(spacing: 2) {
                Text(title(for: interval, isCurrent: isCurrent))
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(Palette.primary)
                Text(range(of: interval))
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
            }
            .accessibilityElement(children: .combine)

            Spacer()

            Button("Next \(period.title.lowercased())", systemImage: "chevron.right") {
                anchor = StatsCalculator.shift(anchor, by: 1, period: period)
            }
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            .disabled(isCurrent)
        }
        .font(.title3.weight(.semibold))
    }

    private func title(for interval: DateInterval, isCurrent: Bool) -> String {
        switch period {
        case .week: isCurrent ? "This Week" : "Week"
        case .month: isCurrent ? "This Month" : interval.start.formatted(.dateTime.month(.wide))
        }
    }

    private func range(of interval: DateInterval) -> String {
        let last = interval.end.addingTimeInterval(-1)
        switch period {
        case .week:
            return "\(interval.start.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day().year()))"
        case .month:
            return interval.start.formatted(.dateTime.month(.wide).year())
        }
    }

    // MARK: - Totals

    private func totals(_ summary: StatsSummary) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            MetricCard(label: "Distance", value: summary.distance.formattedDistance(units))
            MetricCard(label: "Moving time", value: summary.movingTime.formattedHoursMinutes)
            MetricCard(label: "Climbed", value: summary.elevationGain.formattedElevation(units))
            MetricCard(label: summary.count == 1 ? "Session" : "Sessions", value: "\(summary.count)")
        }
    }

    // MARK: - Chart

    private func axisLabel(_ date: Date?) -> String {
        guard let date else { return "" }
        return period == .week
            ? date.formatted(.dateTime.weekday(.narrow))
            : date.formatted(.dateTime.day())
    }

    private func chartCard(_ summary: StatsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Distance per day", trailing: units.distanceUnit)

            Chart(summary.days) { day in
                BarMark(
                    x: .value("Day", day.date, unit: .day),
                    y: .value("Distance", units.distanceValue(day.distance))
                )
                .foregroundStyle(Calendar.current.isDateInToday(day.date) ? Palette.lime : Palette.sage)
                .cornerRadius(3)
                .accessibilityLabel(Text(day.date.formatted(.dateTime.weekday(.wide).month().day())))
                .accessibilityValue(Text(day.distance.formattedDistance(units)))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: period == .week ? 1 : 7)) { value in
                    AxisGridLine().foregroundStyle(Palette.hairline)
                    AxisValueLabel(centered: period == .week) {
                        Text(axisLabel(value.as(Date.self)))
                            .font(.caption2)
                            .foregroundStyle(Palette.tertiary)
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Palette.hairline)
                    AxisValueLabel()
                        .font(.caption2)
                        .foregroundStyle(Palette.tertiary)
                }
            }
            .frame(height: 200)
            .overlay {
                if summary.count == 0 {
                    Text("No hikes or walks")
                        .font(.footnote)
                        .foregroundStyle(Palette.tertiary)
                }
            }
        }
        .padding(16)
        .surface(radius: 16)
    }
}

/// A small bar for each day of the week, with today's in the accent colour. Used on Home.
struct WeekBars: View {
    let days: [StatsDay]

    var body: some View {
        let longest = max(days.map(\.distance).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(days) { day in
                let isToday = Calendar.current.isDateInToday(day.date)
                VStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(day.distance > 0 ? (isToday ? Palette.lime : Palette.sage) : Palette.hairline)
                        .shadow(color: isToday && day.distance > 0 ? Palette.lime.opacity(0.6) : .clear, radius: 4)
                        .frame(height: max(3, 26 * day.distance / longest))
                        .frame(height: 26, alignment: .bottom)
                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption2)
                        .foregroundStyle(isToday ? Palette.primary : Palette.tertiary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }
}
