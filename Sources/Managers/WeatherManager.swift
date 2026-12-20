import Foundation
import WeatherKit
import CoreLocation

@MainActor
final class WeatherManager: ObservableObject {
    @Published var temperature: Measurement<UnitTemperature>?
    @Published var symbolName: String = "cloud"
    @Published var isFetching = false
    /// For example "Mostly Cloudy".
    @Published var condition: String?
    @Published var windSpeed: Measurement<UnitSpeed>?
    /// Compass point the wind comes from, for example "NE".
    @Published var windDirection: String?
    /// 0 to 1.
    @Published var humidity: Double?
    /// The last request failed (no connection, or WeatherKit refused it); it's tried again soon.
    @Published var failed = false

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
        condition = nil
        windSpeed = nil
        windDirection = nil
        humidity = nil
        lastFetchDate = nil
        lastFetchLocation = nil
        failed = false
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Sample values for the screenshot tour; the simulator has no WeatherKit entitlement.
    func debugFill() {
        temperature = Measurement(value: 4, unit: .celsius)
        symbolName = "cloud.sun.fill"
        condition = "Partly Cloudy"
        windSpeed = Measurement(value: 12, unit: .kilometersPerHour)
        windDirection = "NE"
        humidity = 0.62
    }
    #endif

    func fetchIfNeeded(for location: CLLocation) async {
        guard Self.isEnabled, !isFetching else { return }
        if !failed, let lastDate = lastFetchDate,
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
            condition = weather.currentWeather.condition.description
            windSpeed = weather.currentWeather.wind.speed
            windDirection = weather.currentWeather.wind.compassDirection.abbreviation
            humidity = weather.currentWeather.humidity
            lastFetchDate = Date()
            lastFetchLocation = location
            failed = false
        } catch {
            // Weather is non-critical: the widget shows "Unavailable" and Home tries again.
            print("HikApp weather: \(error)")
            failed = true
        }
    }
}
