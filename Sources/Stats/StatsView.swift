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
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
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
                    .font(.headline)
                Text(range(of: interval))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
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
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            SummaryStatCard(label: "Distance", value: summary.distance.formattedDistance(units), icon: "map.fill", color: .blue)
            SummaryStatCard(label: "Moving Time", value: summary.movingTime.formattedHoursMinutes, icon: "clock.fill", color: .purple)
            SummaryStatCard(label: "Elev. Gain", value: summary.elevationGain.formattedElevation(units), icon: "arrow.up.right", color: .green)
            SummaryStatCard(label: summary.count == 1 ? "Session" : "Sessions", value: "\(summary.count)", icon: "figure.hiking", color: .orange)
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
            Text("Distance per day (\(units.distanceUnit))")
                .font(.headline)

            Chart(summary.days) { day in
                BarMark(
                    x: .value("Day", day.date, unit: .day),
                    y: .value("Distance", units.distanceValue(day.distance))
                )
                .foregroundStyle(Color.accentColor.gradient)
                .cornerRadius(4)
                .accessibilityLabel(Text(day.date.formatted(.dateTime.weekday(.wide).month().day())))
                .accessibilityValue(Text(day.distance.formattedDistance(units)))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: period == .week ? 1 : 7)) { value in
                    AxisGridLine()
                    AxisValueLabel(centered: period == .week) {
                        Text(axisLabel(value.as(Date.self)))
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 200)
            .overlay {
                if summary.count == 0 {
                    Text("No hikes or walks")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
