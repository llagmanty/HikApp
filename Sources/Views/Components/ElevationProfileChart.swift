import Charts
import SwiftUI

/// Altitude along the route: a thin line over a soft fill, with a dotted line at the highest point,
/// like Tesar's "Distance to the pipe" chart, drawn in pale lime with a glowing end dot like the
/// reference dashboard's step charts. The compact form, for the recording panel, keeps only a faint grid.
struct ElevationProfileChart: View {
    let profile: [ProfilePoint]
    let units: UnitSystem
    var compact = false

    private var highest: ProfilePoint? { profile.max { $0.altitude < $1.altitude } }
    private var lowestAltitude: Double { profile.map(\.altitude).min() ?? 0 }

    var body: some View {
        if profile.count < 2 {
            Text("The elevation profile appears after a few minutes.")
                .font(.footnote)
                .foregroundStyle(Palette.tertiary)
                .frame(maxWidth: .infinity, minHeight: compact ? 36 : 120)
        } else {
            chart
        }
    }

    private var chart: some View {
        let floor = lowestAltitude - max(4, ((highest?.altitude ?? lowestAltitude) - lowestAltitude) * 0.15)
        return Chart {
            ForEach(profile) { point in
                AreaMark(
                    x: .value("Distance", units.distanceValue(point.distance)),
                    yStart: .value("Floor", floor),
                    yEnd: .value("Altitude", point.altitude)
                )
                .foregroundStyle(LinearGradient(colors: [Palette.lime.opacity(0.22), Palette.lime.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Distance", units.distanceValue(point.distance)),
                    y: .value("Altitude", point.altitude)
                )
                .foregroundStyle(Palette.lime)
                .lineStyle(StrokeStyle(lineWidth: compact ? 1.5 : 1.8))
                .interpolationMethod(.monotone)
            }
            // The latest point: a dot inside a soft ring.
            if let last = profile.last {
                PointMark(
                    x: .value("Distance", units.distanceValue(last.distance)),
                    y: .value("Altitude", last.altitude)
                )
                .symbolSize(compact ? 150 : 180)
                .foregroundStyle(Palette.lime.opacity(0.22))
                PointMark(
                    x: .value("Distance", units.distanceValue(last.distance)),
                    y: .value("Altitude", last.altitude)
                )
                .symbolSize(compact ? 30 : 36)
                .foregroundStyle(Palette.lime)
            }
            if let highest, !compact {
                RuleMark(y: .value("Highest", highest.altitude))
                    .foregroundStyle(Palette.sand.opacity(0.8))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Highest \(highest.altitude.formattedElevation(units))")
                            .font(.caption2)
                            .foregroundStyle(Palette.secondary)
                    }
                PointMark(
                    x: .value("Distance", units.distanceValue(highest.distance)),
                    y: .value("Altitude", highest.altitude)
                )
                .symbolSize(28)
                .foregroundStyle(Palette.sand)
            }
        }
        .chartYScale(domain: floor...((highest?.altitude ?? 0) + (compact ? 4 : 8)))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Palette.hairline)
                AxisValueLabel {
                    if let distance = value.as(Double.self) {
                        Text(String(format: "%.1f %@", distance, units.distanceUnit))
                            .font(.caption2)
                            .foregroundStyle(Palette.tertiary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(Palette.hairline)
                AxisValueLabel {
                    if let altitude = value.as(Double.self) {
                        Text(altitude.formattedElevation(units))
                            .font(.caption2)
                            .foregroundStyle(Palette.tertiary)
                    }
                }
            }
        }
        .chartXAxis(compact ? .hidden : .automatic)
        .chartYAxis(compact ? .hidden : .automatic)
        .chartPlotStyle { plot in
            // A faint grid behind the compact chart, as on the reference cards.
            plot.background {
                if compact {
                    GridLines()
                }
            }
        }
        .frame(height: compact ? 44 : 140)
        .accessibilityElement()
        .accessibilityLabel("Elevation profile")
        .accessibilityValue(highest.map { "Highest point \($0.altitude.formattedElevation(units))" } ?? "")
    }
}

/// A faint square grid.
private struct GridLines: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 18
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += step }
            var y: CGFloat = size.height
            while y >= 0 { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y -= step }
            context.stroke(path, with: .color(Palette.hairline), lineWidth: 0.5)
        }
    }
}
