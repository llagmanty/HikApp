import Foundation

/// Units setting: Automatic follows the iPhone's region; Metric or Imperial override it.
nonisolated enum UnitSystem: String, CaseIterable, Identifiable, Sendable {
    case automatic, metric, imperial

    /// UserDefaults key, used with `@AppStorage`.
    static let storageKey = "units"

    var id: Self { self }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .metric: "Metric"
        case .imperial: "Imperial"
        }
    }

    /// Metric or imperial. Automatic uses imperial only where the region uses US units.
    func resolved(for locale: Locale = .current) -> UnitSystem {
        switch self {
        case .metric, .imperial: self
        case .automatic: locale.measurementSystem == .us ? .imperial : .metric
        }
    }

    /// Short unit names, for example "km, m".
    var unitNames: String {
        resolved() == .imperial ? "mi, ft" : "km, m"
    }

    static let metresPerMile = 1_609.344
    static let feetPerMetre = 3.280_84

    /// Distance in kilometres or miles, for charts.
    func distanceValue(_ metres: Double) -> Double {
        resolved() == .imperial ? metres / Self.metresPerMile : metres / 1_000
    }

    /// "km" or "mi".
    var distanceUnit: String {
        resolved() == .imperial ? "mi" : "km"
    }
}

nonisolated extension Double {
    /// Seconds as "12:34" or "1:02:03".
    var formattedDuration: String {
        let total = Int(self)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%02d:%02d", m, s)
    }

    /// Seconds as "3 h 12 min" or "45 min", for totals.
    var formattedHoursMinutes: String {
        let minutes = Int((self / 60).rounded())
        let h = minutes / 60, m = minutes % 60
        return h > 0 ? "\(h) h \(m) min" : "\(m) min"
    }

    /// Metres as "2.35 km" or "750 m"; in imperial "1.46 mi", or "820 ft" under a tenth of a mile.
    func formattedDistance(_ units: UnitSystem) -> String {
        if units.resolved() == .imperial {
            let miles = self / UnitSystem.metresPerMile
            return miles >= 0.1
                ? String(format: "%.2f mi", miles)
                : String(format: "%.0f ft", self * UnitSystem.feetPerMetre)
        }
        return self >= 1000
            ? String(format: "%.2f km", self / 1000)
            : String(format: "%.0f m", self)
    }

    /// Metres of elevation as "60 m" or "197 ft".
    func formattedElevation(_ units: UnitSystem) -> String {
        units.resolved() == .imperial
            ? String(format: "%.0f ft", self * UnitSystem.feetPerMetre)
            : String(format: "%.0f m", self)
    }

    /// Metres per second as pace: "12:30 /km" or "20:07 /mi". A dash when standing still.
    func formattedPace(_ units: UnitSystem) -> String {
        let unitLength = units.resolved() == .imperial ? UnitSystem.metresPerMile : 1_000
        let suffix = units.resolved() == .imperial ? "/mi" : "/km"
        guard self > 0.1 else { return "– \(suffix)" }
        let seconds = Int((unitLength / self).rounded())
        guard seconds < 100 * 60 else { return "– \(suffix)" }
        return String(format: "%d:%02d %@", seconds / 60, seconds % 60, suffix)
    }

    /// Metres per second as "4.7 km/h" or "2.9 mph".
    func formattedSpeed(_ units: UnitSystem) -> String {
        units.resolved() == .imperial
            ? String(format: "%.1f mph", self * 3600 / UnitSystem.metresPerMile)
            : String(format: "%.1f km/h", self * 3.6)
    }
}

nonisolated extension Measurement where UnitType == UnitTemperature {
    /// "21°C" or "70°F", following the units setting.
    func formatted(_ units: UnitSystem) -> String {
        let unit: UnitTemperature = units.resolved() == .imperial ? .fahrenheit : .celsius
        return String(format: "%.0f°%@", converted(to: unit).value, unit == .fahrenheit ? "F" : "C")
    }
}
