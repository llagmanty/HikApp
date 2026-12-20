import CoreLocation
import Foundation

/// One recorded GPS fix. Plain values so a session can be saved to disk and restored after a crash.
nonisolated struct TrackPoint: Codable, Equatable, Sendable {
    var latitude: Double
    var longitude: Double
    var altitude: Double
    var horizontalAccuracy: Double
    var verticalAccuracy: Double
    var speed: Double
    var timestamp: Date
    /// Increases after every pause, so the route and distance never bridge the gap.
    var segment: Int

    init(_ location: CLLocation, segment: Int) {
        latitude = location.coordinate.latitude
        longitude = location.coordinate.longitude
        altitude = location.altitude
        horizontalAccuracy = location.horizontalAccuracy
        verticalAccuracy = location.verticalAccuracy
        speed = location.speed
        timestamp = location.timestamp
        self.segment = segment
    }

    var location: CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            altitude: altitude,
            horizontalAccuracy: horizontalAccuracy,
            verticalAccuracy: verticalAccuracy,
            course: -1,
            speed: speed,
            timestamp: timestamp
        )
    }

    /// Distance along the route, adding only steps inside the same segment.
    static func distance(of points: [TrackPoint]) -> CLLocationDistance {
        zip(points, points.dropFirst()).reduce(0) { total, pair in
            guard pair.0.segment == pair.1.segment else { return total }
            return total + pair.1.location.distance(from: pair.0.location)
        }
    }
}

/// Altitude at a distance along the route, for the elevation profile.
nonisolated struct ProfilePoint: Equatable, Sendable, Identifiable {
    /// Metres from the start.
    var distance: Double
    /// Metres.
    var altitude: Double
    var id: Double { distance }
}

/// Shapes drawn from a route: the elevation profile and the markers at each kilometre or mile.
nonisolated enum RouteGeometry {
    /// Altitude against distance, thinned to at most `maxPoints` and lightly smoothed.
    static func profile(of points: [TrackPoint], maxPoints: Int = 120) -> [ProfilePoint] {
        guard points.count > 1 else { return [] }
        var result: [ProfilePoint] = [ProfilePoint(distance: 0, altitude: points[0].altitude)]
        var travelled = 0.0
        for (previous, point) in zip(points, points.dropFirst()) {
            if previous.segment == point.segment {
                travelled += point.location.distance(from: previous.location)
            }
            result.append(ProfilePoint(distance: travelled, altitude: point.altitude))
        }
        // Average neighbours so GPS noise doesn't show as spikes.
        let window = 2
        let smoothed = result.indices.map { i -> ProfilePoint in
            let range = max(0, i - window)...min(result.count - 1, i + window)
            let mean = result[range].map(\.altitude).reduce(0, +) / Double(range.count)
            return ProfilePoint(distance: result[i].distance, altitude: mean)
        }
        guard smoothed.count > maxPoints else { return smoothed }
        let step = Double(smoothed.count - 1) / Double(maxPoints - 1)
        return (0..<maxPoints).map { smoothed[Int((Double($0) * step).rounded())] }
    }

    /// Compass direction from one point to another, in degrees clockwise from north (0..<360).
    static func bearing(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> CLLocationDirection {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Where the route passes each whole `interval` (for example every 1,000 m), skipping pause gaps.
    /// Returns the marker number (1, 2, 3...) and its coordinate.
    static func markers(along segments: [[CLLocationCoordinate2D]], every interval: Double) -> [(number: Int, coordinate: CLLocationCoordinate2D)] {
        guard interval > 0 else { return [] }
        var result: [(number: Int, coordinate: CLLocationCoordinate2D)] = []
        var travelled = 0.0
        var next = interval
        for line in segments {
            for (a, b) in zip(line, line.dropFirst()) {
                let step = CLLocation(latitude: a.latitude, longitude: a.longitude)
                    .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
                guard step > 0 else { continue }
                while travelled + step >= next {
                    let t = (next - travelled) / step
                    let coordinate = CLLocationCoordinate2D(
                        latitude: a.latitude + (b.latitude - a.latitude) * t,
                        longitude: a.longitude + (b.longitude - a.longitude) * t
                    )
                    result.append((Int((next / interval).rounded()), coordinate))
                    next += interval
                }
                travelled += step
            }
        }
        return result
    }
}
