import CoreGraphics
import CoreLocation
import Foundation
import WeatherKit

/// Rain and snow for the next 12 hours around you, from Apple Weather (Miguel, Dec 20 2026).
///
/// WeatherKit has no radar or map images, so HikApp asks it for the hourly forecast at a 5 × 5 grid
/// of points about 7.5 km apart (30 km square, centred on you) and draws the map itself, blending
/// between points. Coarse, but every value is Apple's forecast.
/// Immutable once made; the images are drawn when it's made, which for a loaded forecast is off
/// the main thread, so showing it never stalls the map.
nonisolated struct PrecipitationForecast: @unchecked Sendable {
    /// Points per side.
    static let gridSize = 5
    /// Distance between neighbouring points.
    static let spacing: CLLocationDistance = 7_500
    static let hours = 12

    let center: CLLocationCoordinate2D
    let loadedAt: Date
    /// The start of each hour shown.
    let dates: [Date]
    /// For each hour, mm of precipitation per point, row by row from north to south, west to east.
    let amounts: [[Float]]
    /// For each hour, whether each point's precipitation is snow or sleet.
    let snow: [[Bool]]
    /// One map image per hour (see `image(amounts:snow:size:)`).
    let images: [CGImage]

    init(center: CLLocationCoordinate2D, loadedAt: Date, dates: [Date], amounts: [[Float]], snow: [[Bool]]) {
        self.center = center
        self.loadedAt = loadedAt
        self.dates = dates
        self.amounts = amounts
        self.snow = snow
        images = zip(amounts, snow).compactMap { Self.image(amounts: $0, snow: $1, size: 128) }
    }

    /// South-west and north-east corners of the area drawn (half a cell beyond the outer points).
    var bounds: (southWest: CLLocationCoordinate2D, northEast: CLLocationCoordinate2D) {
        let half = Self.spacing * Double(Self.gridSize) / 2
        let dLat = half / 111_320
        let dLon = half / (111_320 * max(0.2, cos(center.latitude * .pi / 180)))
        return (CLLocationCoordinate2D(latitude: center.latitude - dLat, longitude: center.longitude - dLon),
                CLLocationCoordinate2D(latitude: center.latitude + dLat, longitude: center.longitude + dLon))
    }

    /// Whether any point gets rain or snow in the next 12 hours.
    var hasPrecipitation: Bool { amounts.contains { $0.contains { $0 >= Self.visible } } }

    /// The first hour with rain or snow at your spot (the middle point), if any.
    var firstHereIndex: Int? {
        let middle = (Self.gridSize * Self.gridSize) / 2
        return amounts.firstIndex { $0.indices.contains(middle) && $0[middle] >= Self.visible }
    }

    /// Below this, nothing is drawn (mm in the hour).
    static let visible: Float = 0.08

    static func gridCoordinates(around center: CLLocationCoordinate2D) -> [CLLocationCoordinate2D] {
        let n = gridSize
        let mid = Double(n - 1) / 2
        let dLat = spacing / 111_320
        let dLon = spacing / (111_320 * max(0.2, cos(center.latitude * .pi / 180)))
        var points: [CLLocationCoordinate2D] = []
        for row in 0..<n {
            for column in 0..<n {
                points.append(CLLocationCoordinate2D(latitude: center.latitude + (mid - Double(row)) * dLat,
                                                     longitude: center.longitude + (Double(column) - mid) * dLon))
            }
        }
        return points
    }

    /// Asks Apple Weather for the hourly forecast at every point, a few at a time.
    static func load(center: CLLocationCoordinate2D) async throws -> PrecipitationForecast {
        let points = gridCoordinates(around: center)
        let now = Date()
        let startOfHour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        var results = [[HourSample]?](repeating: nil, count: points.count)
        try await withThrowingTaskGroup(of: (Int, [HourSample]?).self) { group in
            var next = 0
            func addNext() {
                guard next < points.count else { return }
                let index = next
                let point = points[index]
                next += 1
                group.addTask {
                    let location = CLLocation(latitude: point.latitude, longitude: point.longitude)
                    let forecast = try? await WeatherService.shared.weather(for: location, including: .hourly)
                    let samples: [HourSample]? = forecast.map { forecast in
                        forecast.forecast
                            .filter { $0.date >= startOfHour }
                            .prefix(hours)
                            .map(HourSample.init)
                    }
                    return (index, samples)
                }
            }
            // Five requests at a time.
            for _ in 0..<5 { addNext() }
            while let (index, samples) = try await group.next() {
                results[index] = samples
                addNext()
            }
        }
        let loaded = results.compactMap { $0 }
        guard loaded.count * 2 > points.count, let reference = loaded.max(by: { $0.count < $1.count }), !reference.isEmpty else {
            throw WeatherError.unavailable
        }
        let dates = reference.map(\.date)
        var amounts: [[Float]] = []
        var snow: [[Bool]] = []
        for hour in dates.indices {
            amounts.append(results.map { samples in
                guard let samples, samples.indices.contains(hour) else { return 0 }
                return samples[hour].amount
            })
            snow.append(results.map { samples in
                guard let samples, samples.indices.contains(hour) else { return false }
                return samples[hour].snow
            })
        }
        return PrecipitationForecast(center: center, loadedAt: now, dates: dates, amounts: amounts, snow: snow)
    }

    enum WeatherError: Error { case unavailable }

    /// One point's forecast for one hour.
    struct HourSample: Sendable {
        let date: Date
        let amount: Float
        let snow: Bool

        init(_ hour: HourWeather) {
            date = hour.date
            var mm = Float(hour.precipitationAmount.converted(to: .millimeters).value)
            // A likely shower with no amount yet: show it as light.
            if mm < PrecipitationForecast.visible, hour.precipitationChance >= 0.5, hour.precipitation != Precipitation.none {
                mm = 0.12
            }
            amount = mm
            snow = hour.precipitation == .snow || hour.precipitation == .sleet
        }
    }

    // MARK: - Drawing

    /// One hour's image: the grid blended smoothly between points, coloured like a weather map
    /// (greens to red for rain, blues for snow), transparent where it's dry.

    static func image(amounts: [Float], snow: [Bool], size: Int) -> CGImage? {
        let n = gridSize
        guard amounts.count == n * n else { return nil }
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            // Pixel centre in grid units (0…n-1), top row north.
            let gy = (Double(y) + 0.5) / Double(size) * Double(n) - 0.5
            for x in 0..<size {
                let gx = (Double(x) + 0.5) / Double(size) * Double(n) - 0.5
                let x0 = min(max(Int(floor(gx)), 0), n - 1), y0 = min(max(Int(floor(gy)), 0), n - 1)
                let x1 = min(x0 + 1, n - 1), y1 = min(y0 + 1, n - 1)
                let fx = Float(min(max(gx - Double(x0), 0), 1)), fy = Float(min(max(gy - Double(y0), 0), 1))
                func blend(_ value: (Int) -> Float) -> Float {
                    let top = value(y0 * n + x0) * (1 - fx) + value(y0 * n + x1) * fx
                    let bottom = value(y1 * n + x0) * (1 - fx) + value(y1 * n + x1) * fx
                    return top * (1 - fy) + bottom * fy
                }
                let mm = blend { amounts[$0] }
                guard mm >= visible else { continue }
                // Rain and snow colours mixed where they meet, so there's no hard line between them.
                let snowiness = blend { snow[$0] ? 1 : 0 }
                let rain = color(mm: mm, snow: false), flakes = color(mm: mm, snow: true)
                let mix = { (a: Float, b: Float) in a * (1 - snowiness) + b * snowiness }
                // Fades out over the outer half cell, so the forecast area has no hard edge.
                let edge = min(min(Double(x), Double(size - 1 - x)), min(Double(y), Double(size - 1 - y)))
                    / (Double(size) / Double(n) * 0.75)
                let fade = Float(min(1, edge * edge * (3 - 2 * min(1, edge))))
                let (r, g, b) = (mix(rain.0, flakes.0), mix(rain.1, flakes.1), mix(rain.2, flakes.2))
                let a = mix(rain.3, flakes.3) * fade
                let i = (y * size + x) * 4
                // Premultiplied alpha.
                pixels[i] = UInt8(r * a * 255)
                pixels[i + 1] = UInt8(g * a * 255)
                pixels[i + 2] = UInt8(b * a * 255)
                pixels[i + 3] = UInt8(a * 255)
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Colour for an hourly amount, eased between steps so edges stay soft (the lightest rain fades
    /// in from nothing, so a shower's edge isn't a hard line).
    static func color(mm: Float, snow: Bool) -> (Float, Float, Float, Float) {
        let stops: [(Float, (Float, Float, Float), Float)] = snow
            ? [(0.08, (0.80, 0.90, 1.00), 0.0), (0.3, (0.80, 0.90, 1.00), 0.30), (0.6, (0.62, 0.80, 1.00), 0.50),
               (2, (0.42, 0.62, 0.98), 0.62), (5, (0.30, 0.42, 0.92), 0.72)]
            : [(0.08, (0.55, 0.86, 0.50), 0.0), (0.3, (0.55, 0.86, 0.50), 0.28), (0.6, (0.27, 0.74, 0.36), 0.48),
               (2, (0.96, 0.84, 0.25), 0.60), (5, (0.95, 0.58, 0.20), 0.68), (10, (0.90, 0.28, 0.30), 0.74)]
        guard mm > stops[0].0 else { return (stops[0].1.0, stops[0].1.1, stops[0].1.2, stops[0].2) }
        for (low, high) in zip(stops, stops.dropFirst()) where mm < high.0 {
            let t = (mm - low.0) / (high.0 - low.0)
            return (low.1.0 + (high.1.0 - low.1.0) * t, low.1.1 + (high.1.1 - low.1.1) * t,
                    low.1.2 + (high.1.2 - low.1.2) * t, low.2 + (high.2 - low.2) * t)
        }
        let last = stops[stops.count - 1]
        return (last.1.0, last.1.1, last.1.2, last.2)
    }

    #if DEBUG
    /// A band of rain crossing from the west, with snow to the north, for screenshots (the
    /// simulator can't reach WeatherKit).
    static func sample(center: CLLocationCoordinate2D) -> PrecipitationForecast {
        let n = gridSize
        let start = Calendar.current.dateInterval(of: .hour, for: Date())?.start ?? Date()
        var amounts: [[Float]] = []
        var snow: [[Bool]] = []
        for hour in 0..<hours {
            var row: [Float] = []
            var snowRow: [Bool] = []
            for r in 0..<n {
                for c in 0..<n {
                    let front = Double(hour) * 0.55 - 2
                    let d = Double(c) - front - Double(r) * 0.3
                    row.append(Float(max(0, 6 * exp(-d * d / 1.6))))
                    snowRow.append(r == 0)
                }
            }
            amounts.append(row)
            snow.append(snowRow)
        }
        return PrecipitationForecast(center: center, loadedAt: Date(),
                                     dates: (0..<hours).map { start.addingTimeInterval(Double($0) * 3600) },
                                     amounts: amounts, snow: snow)
    }
    #endif
}

/// Loads the forecast when needed: at most every 30 minutes, or after moving 5 km. Off when the
/// Weather switch in Settings is off.
@MainActor
@Observable
final class PrecipitationManager {
    static let shared = PrecipitationManager()

    /// UserDefaults key for "Show on Home map" in Settings (on by default).
    static let homeKey = "precipitationOnHome"

    private(set) var forecast: PrecipitationForecast?
    private(set) var isLoading = false
    private(set) var failed = false

    func loadIfNeeded(center: CLLocationCoordinate2D) async {
        guard WeatherManager.isEnabled, !isLoading else { return }
        let here = CLLocation(latitude: center.latitude, longitude: center.longitude)
        if let forecast, !failed, Date().timeIntervalSince(forecast.loadedAt) < 1_800,
           here.distance(from: CLLocation(latitude: forecast.center.latitude, longitude: forecast.center.longitude)) < 5_000 {
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            forecast = try await PrecipitationForecast.load(center: center)
            failed = false
        } catch {
            failed = true
        }
    }

    func clear() {
        forecast = nil
        failed = false
    }

    #if DEBUG
    func useSample(center: CLLocationCoordinate2D) {
        forecast = .sample(center: center)
        failed = false
    }
    #endif
}
