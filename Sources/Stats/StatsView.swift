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

    private var previousSummary: StatsSummary {
        StatsCalculator.summary(of: sessions.map(\.stat), period: period,
                                containing: StatsCalculator.shift(anchor, by: -1, period: period))
    }

    /// Pushed inside the Hiker Hub: no navigation stack of its own and no Done.
    let embedded: Bool

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    var body: some View {
        Group {
            if embedded {
                page
            } else {
                NavigationStack { page }
            }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.statsPeriod) { _, value in period = value }
        #endif
    }

    /// The screen itself: in its own navigation stack as a sheet, or pushed inside the Hiker Hub.
    @ViewBuilder private var page: some View {
        let summary = summary
        let previous = previousSummary
            ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Period", selection: $period) {
                        ForEach(StatsPeriod.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .id("top")

                    periodHeader(summary.interval)
                    distanceCard(summary, previous: previous)
                    comparisonCard(summary, previous: previous)
                    smallCards(summary)
                        .id("statsEnd")
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            #if DEBUG && targetEnvironment(simulator)
            .onChange(of: TourDriver.shared.scrollStatsToEnd) { _, scroll in
                withAnimation(nil) { proxy.scrollTo(scroll ? "statsEnd" : "top", anchor: scroll ? .bottom : .top) }
            }
            #endif
            }
            .topoBackground(opacity: 0.25)
            .navigationTitle("Stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .onChange(of: period) { anchor = Date() }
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

    // MARK: - Distance (hero)

    /// Like the reference's "Live Yield Volume": a large split number and a dense column chart,
    /// with days that have a hike or walk as glowing lime bars and last period's distance as small dashes.
    private func distanceCard(_ summary: StatsSummary, previous: StatsSummary) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Distance")
                    .font(.title3.italic())
                    .foregroundStyle(Palette.primary)
                Spacer()
                Text(summary.count == 1 ? "1 session" : "\(summary.count) sessions")
                    .font(.footnote.italic())
                    .foregroundStyle(Palette.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                SplitNumber(value: units.distanceValue(summary.distance), unit: units.distanceUnit)
                Text("\(units.distanceUnit == "km" ? "kilometres" : "miles") this \(period.title.lowercased())")
                    .font(.footnote.italic())
                    .foregroundStyle(Palette.secondary)
            }

            Chart {
                ForEach(Array(summary.days.enumerated()), id: \.offset) { index, day in
                    if day.distance > 0 {
                        BarMark(
                            x: .value("Day", index),
                            yStart: .value("Start", 0),
                            yEnd: .value("Distance", units.distanceValue(day.distance)),
                            width: .fixed(period == .week ? 14 : 6)
                        )
                        .foregroundStyle(LinearGradient(colors: [Palette.lime, Palette.lime.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                        .cornerRadius(2)
                        .shadow(color: Palette.lime.opacity(0.5), radius: 6)

                        PointMark(x: .value("Day", index), y: .value("Distance", units.distanceValue(day.distance)))
                            .symbolSize(period == .week ? 22 : 12)
                            .foregroundStyle(Palette.primary)
                    }
                    if index < previous.days.count, previous.days[index].distance > 0 {
                        PointMark(x: .value("Day", index), y: .value("Last", units.distanceValue(previous.days[index].distance)))
                            .symbol {
                                Capsule()
                                    .fill(Palette.secondary.opacity(0.8))
                                    .frame(width: period == .week ? 12 : 6, height: 2)
                            }
                    }
                }
            }
            .chartXScale(domain: -0.6...(Double(summary.days.count) - 0.4))
            .chartXAxis {
                AxisMarks(values: Array(summary.days.indices)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Palette.hairline)
                    AxisValueLabel {
                        Text(label(for: value.as(Int.self), in: summary))
                            .font(.caption2.italic())
                            .foregroundStyle(isToday(value.as(Int.self), in: summary) ? Palette.primary : Palette.tertiary)
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Palette.hairline)
                    AxisValueLabel()
                        .font(.caption2)
                        .foregroundStyle(Palette.tertiary)
                }
            }
            .frame(height: 170)
            .overlay {
                if summary.count == 0 {
                    Text("No hikes or walks")
                        .font(.footnote.italic())
                        .foregroundStyle(Palette.tertiary)
                }
            }
            .accessibilityLabel("Distance per day")

            HStack(spacing: 14) {
                legend(color: Palette.lime, text: "This \(period.title.lowercased())", bar: true)
                legend(color: Palette.secondary, text: "Last \(period.title.lowercased())", bar: false)
            }
        }
        .padding(18)
        .surface(radius: 22)
    }

    /// Every day in a week; in a month, the 1st and every seventh day after it.
    private func label(for index: Int?, in summary: StatsSummary) -> String {
        guard let index, summary.days.indices.contains(index) else { return "" }
        guard period == .week || index % 7 == 0 else { return "" }
        return axisLabel(summary.days[index].date)
    }

    private func isToday(_ index: Int?, in summary: StatsSummary) -> Bool {
        guard let index, summary.days.indices.contains(index) else { return false }
        return Calendar.current.isDateInToday(summary.days[index].date)
    }

    private func legend(color: Color, text: String, bar: Bool) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1)
                .fill(color)
                .frame(width: bar ? 6 : 12, height: bar ? 12 : 2)
            Text(text)
                .font(.caption2.italic())
                .foregroundStyle(Palette.secondary)
        }
    }

    private func axisLabel(_ date: Date) -> String {
        period == .week
            ? date.formatted(.dateTime.weekday(.narrow))
            : date.formatted(.dateTime.day())
    }

    // MARK: - Comparison

    /// Like the reference's "Irrigation Offset": a signed headline with a muted sign, and a small table
    /// with this period, the last one, and the change; increases in lime, decreases in amber.
    private func comparisonCard(_ summary: StatsSummary, previous: StatsSummary) -> some View {
        let change = summary.distance - previous.distance
        return VStack(alignment: .leading, spacing: 18) {
            Text("Compared with last \(period.title.lowercased())")
                .font(.title3.italic())
                .foregroundStyle(Palette.primary)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(change > 0 ? "+" : change < 0 ? "−" : "±")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Palette.tertiary)
                SplitNumber(value: units.distanceValue(abs(change)), unit: units.distanceUnit, size: 40)
                Spacer()
            }
            .accessibilityElement(children: .combine)

            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 12) {
                GridRow {
                    Text("")
                    header("This")
                    header("Last")
                    header("Change")
                }
                Divider().overlay(Palette.hairline)
                comparisonRow("Distance", summary.distance, previous.distance) { $0.formattedDistance(units) }
                comparisonRow("Moving time", summary.movingTime, previous.movingTime) { $0.formattedHoursMinutes }
                comparisonRow("Climbed", summary.elevationGain, previous.elevationGain) { $0.formattedElevation(units) }
                comparisonRow("Sessions", Double(summary.count), Double(previous.count)) { "\(Int($0))" }
            }
        }
        .padding(18)
        .surface(radius: 22)
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.caption.italic())
            .foregroundStyle(Palette.tertiary)
            .gridColumnAlignment(.trailing)
    }

    private func comparisonRow(_ label: String, _ now: Double, _ before: Double, format: @escaping (Double) -> String) -> some View {
        let difference = now - before
        let threshold = max(abs(before) * 0.02, 0.0001)
        return GridRow {
            Text(label)
                .font(.subheadline.italic())
                .foregroundStyle(Palette.secondary)
            Text(format(now))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Palette.primary)
                .gridColumnAlignment(.trailing)
            Text(format(before))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Palette.secondary)
                .gridColumnAlignment(.trailing)
            Group {
                if abs(difference) < threshold {
                    Text("–").foregroundStyle(Palette.tertiary)
                } else {
                    Label(format(abs(difference)), systemImage: difference > 0 ? "arrow.up.right" : "arrow.down.right")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(difference > 0 ? Palette.lime : Palette.caution)
                }
            }
            .font(.subheadline.italic().monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .gridColumnAlignment(.trailing)
        }
    }

    // MARK: - Small cards

    private func smallCards(_ summary: StatsSummary) -> some View {
        HStack(spacing: 8) {
            MetricCard(label: "Moving time", value: summary.movingTime.formattedHoursMinutes)
            MetricCard(label: "Climbed", value: summary.elevationGain.formattedElevation(units))
        }
    }
}

/// A large number with its whole part bright and its decimals muted, as in the reference's "142,580".
struct SplitNumber: View {
    let value: Double
    let unit: String
    var size: CGFloat = 54

    var body: some View {
        let text = String(format: "%.2f", value)
        let parts = text.split(separator: ".", maxSplits: 1).map(String.init)
        let whole = Text(parts[0]).foregroundStyle(Palette.primary)
        let decimals = Text("." + (parts.count > 1 ? parts[1] : "00")).foregroundStyle(Palette.tertiary)
        let unitText = Text(" " + unit).font(.system(size: size * 0.36).italic()).foregroundStyle(Palette.secondary)
        Text("\(whole)\(decimals)\(unitText)")
            .font(.system(size: size, weight: .light).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityLabel("\(text) \(unit)")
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
