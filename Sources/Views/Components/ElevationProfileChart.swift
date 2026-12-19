import Charts
import SwiftUI

/// Altitude along the route: a thin line over a soft fill, with a dotted line at the highest point,
/// like Tesar's "Distance to the pipe" chart. The compact form has no axes, for the recording panel.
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
                .foregroundStyle(LinearGradient(colors: [Palette.sand.opacity(0.35), Palette.sand.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Distance", units.distanceValue(point.distance)),
                    y: .value("Altitude", point.altitude)
                )
                .foregroundStyle(Palette.primary)
                .lineStyle(StrokeStyle(lineWidth: compact ? 1.2 : 1.5))
                .interpolationMethod(.monotone)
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
                .foregroundStyle(Palette.primary)
            }
        }
        .chartYScale(domain: floor...((highest?.altitude ?? 0) + (compact ? 2 : 8)))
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
        .frame(height: compact ? 36 : 140)
        .accessibilityElement()
        .accessibilityLabel("Elevation profile")
        .accessibilityValue(highest.map { "Highest point \($0.altitude.formattedElevation(units))" } ?? "")
    }
}
