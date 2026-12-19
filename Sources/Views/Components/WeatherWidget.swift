import SwiftUI

struct WeatherWidget: View {
    let temperature: Measurement<UnitTemperature>?
    let symbolName: String
    let isFetching: Bool
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName)
                .symbolRenderingMode(.multicolor)
                .font(.callout)
            if let temp = temperature {
                Text(temp.formatted(units))
                    .font(.system(.callout, design: .rounded).bold())
                    .foregroundStyle(.primary)
            } else if isFetching {
                ProgressView()
                    .scaleEffect(0.7)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}
