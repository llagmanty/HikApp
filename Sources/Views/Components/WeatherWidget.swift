import SwiftUI

/// The weather in one short sentence on a dark pill, as in Tesar: "Mostly Cloudy, 3°C · wind 12 km/h NE".
struct WeatherWidget: View {
    let temperature: Measurement<UnitTemperature>?
    let symbolName: String
    let isFetching: Bool
    var condition: String?
    var windSpeed: Measurement<UnitSpeed>?
    var windDirection: String?
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .symbolRenderingMode(.hierarchical)
                .font(.footnote)
            if temperature != nil {
                Text(sentence)
                    .font(.footnote.monospacedDigit())
                    .lineLimit(1)
            } else if isFetching {
                ProgressView()
                    .controlSize(.mini)
            }
        }
        .foregroundStyle(Palette.primary)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .surface(Palette.panel, radius: 18)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Weather")
        .accessibilityValue(sentence)
    }

    private var sentence: String {
        var parts: [String] = []
        let temp = temperature?.formatted(units) ?? ""
        parts.append([condition, temp].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: ", "))
        if let windSpeed {
            let imperial = units.resolved() == .imperial
            let value = windSpeed.converted(to: imperial ? .milesPerHour : .kilometersPerHour).value
            parts.append("wind \(Int(value.rounded())) \(imperial ? "mph" : "km/h")\(windDirection.map { " \($0)" } ?? "")")
        }
        return parts.joined(separator: " · ")
    }
}
