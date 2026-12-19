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
