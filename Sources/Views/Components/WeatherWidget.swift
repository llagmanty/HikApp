import SwiftUI

/// Current weather as a glass strip of three readings, like the reference's "28° Clear Sky | 12km/h NE | 62% Humidity":
/// a coloured icon, the value, and a short italic label under it.
struct WeatherWidget: View {
    let temperature: Measurement<UnitTemperature>?
    let symbolName: String
    let isFetching: Bool
    var condition: String?
    var windSpeed: Measurement<UnitSpeed>?
    var windDirection: String?
    var humidity: Double?
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The last request failed; the widget says so and a tap tries again.
    var failed = false
    /// No location yet, so nothing to ask for.
    var waitingForLocation = false
    var onRetry: () -> Void = {}
    /// The precipitation forecast as a fourth reading (Miguel, Dec 20 2026): an animated cloud, the
    /// hour the map animation is showing, and rain or snow; a tap opens the precipitation map.
    var precipitation: PrecipitationReading?
    var onPrecipitationTap: () -> Void = {}

    /// What the precipitation reading shows.
    struct PrecipitationReading: Equatable {
        /// "Now" or a time such as "3 PM".
        let time: String
        /// "Rain & snow", or "Dry" when none is expected in the next 12 hours.
        let label: String
        /// Rain or snow expected, so the cloud animates.
        let wet: Bool
    }

    var body: some View {
        HStack(spacing: 0) {
            if let temperature {
                reading(value: temperature.formatted(units), label: condition ?? "Now") {
                    Image(systemName: symbolName).symbolRenderingMode(.multicolor)
                }
                if let windText {
                    divider
                    reading(value: windText, label: windDirection ?? "Wind") {
                        Image(systemName: "wind").foregroundStyle(Palette.lime)
                    }
                }
                if let humidity {
                    divider
                    reading(value: "\(Int((humidity * 100).rounded()))%", label: "Humidity") {
                        Image(systemName: "drop.fill").foregroundStyle(Palette.sky)
                    }
                }
                if let precipitation {
                    divider
                    precipitationReading(precipitation)
                }
            } else {
                // The same three readings with dashes, so the widget keeps its place and size.
                reading(value: "--°", label: placeholderStatus) {
                    if isFetching {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: failed ? "arrow.clockwise" : "cloud")
                            .foregroundStyle(Palette.secondary)
                    }
                }
                divider
                reading(value: "-- \(units.resolved() == .imperial ? "mph" : "km/h")", label: "Wind") {
                    Image(systemName: "wind").foregroundStyle(Palette.lime.opacity(0.5))
                }
                divider
                reading(value: "--%", label: "Humidity") {
                    Image(systemName: "drop.fill").foregroundStyle(Palette.sky.opacity(0.5))
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .glassSurface(radius: 24)
        .contentShape(Rectangle())
        .onTapGesture { if temperature == nil, failed { onRetry() } }
        .accessibilityElement(children: precipitation == nil ? .combine : .contain)
        .accessibilityLabel("Weather")
        .accessibilityHint(temperature == nil && failed ? "Double-tap to try again" : "")
    }

    private var placeholderStatus: String {
        if isFetching { return "Loading" }
        if failed { return "Tap to retry" }
        if waitingForLocation { return "Finding you" }
        return "Now"
    }

    private var windText: String? {
        guard let windSpeed else { return nil }
        let imperial = units.resolved() == .imperial
        let value = windSpeed.converted(to: imperial ? .milesPerHour : .kilometersPerHour).value
        return "\(Int(value.rounded())) \(imperial ? "mph" : "km/h")"
    }

    private var divider: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(width: 1, height: 26)
    }

    private func precipitationReading(_ reading: PrecipitationReading) -> some View {
        Button(action: onPrecipitationTap) {
            self.reading(value: reading.time, label: reading.label) {
                Image(systemName: reading.wet ? "cloud.rain.fill" : "cloud.sun.fill")
                    .symbolRenderingMode(.multicolor)
                    // Rain falling from the cloud while the forecast plays.
                    .symbolEffect(.variableColor.iterative.dimInactiveLayers, options: .repeating, isActive: reading.wet && !reduceMotion)
            }
            .contentTransition(.numericText())
            .animation(.easeInOut(duration: 0.25), value: reading.time)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(reading.wet ? "Precipitation forecast, showing \(reading.time)" : "No rain or snow expected in the next 12 hours")
        .accessibilityHint("Opens the precipitation map")
    }

    private func reading<Icon: View>(value: String, label: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: precipitation == nil ? 8 : 5) {
            icon()
                .font(.system(size: 14))
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Palette.primary)
                Text(label)
                    .font(.caption2.italic())
                    .foregroundStyle(Palette.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, precipitation == nil ? 7 : 3)
        // Three (or four) equal columns, so the readings sit evenly across the full width.
        .frame(maxWidth: .infinity)
    }
}
