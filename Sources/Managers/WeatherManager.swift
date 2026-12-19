import Foundation
import WeatherKit
import CoreLocation

@MainActor
final class WeatherManager: ObservableObject {
    @Published var temperature: Measurement<UnitTemperature>?
    @Published var symbolName: String = "cloud"
    @Published var isFetching = false

    private let service = WeatherService.shared
    private var lastFetchDate: Date?
    private var lastFetchLocation: CLLocation?

    /// UserDefaults key for the Weather switch in Settings (on by default).
    static let enabledKey = "weatherEnabled"

    /// When off, HikApp makes no network requests at all.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Forgets the current weather, for example when the Weather switch is turned off.
    func clear() {
        temperature = nil
        symbolName = "cloud"
        lastFetchDate = nil
        lastFetchLocation = nil
    }

    func fetchIfNeeded(for location: CLLocation) async {
        guard Self.isEnabled else { return }
        if let lastDate = lastFetchDate,
           let lastLoc = lastFetchLocation,
           Date().timeIntervalSince(lastDate) < 900,
           lastLoc.distance(from: location) < 10_000 {
            return
        }
        await fetch(for: location)
    }

    private func fetch(for location: CLLocation) async {
        isFetching = true
        defer { isFetching = false }
        do {
            let weather = try await service.weather(for: location)
            // The switch may have been turned off while the request was out.
            guard Self.isEnabled else { return }
            temperature = weather.currentWeather.temperature
            symbolName = weather.currentWeather.symbolName
            lastFetchDate = Date()
            lastFetchLocation = location
        } catch {
            // weather is non-critical
        }
    }
}
