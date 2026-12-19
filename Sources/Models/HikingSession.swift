import CoreLocation
import Foundation

nonisolated struct HikingSession: Identifiable {
    var id: Date { startTime }
    let startTime: Date
    var endTime: Date?
    var waypoints: [CLLocation] = []
    /// The route with pause segments, as recorded. Empty for sessions built from bare waypoints.
    var routePoints: [TrackPoint] = []

    // Values measured live by `SessionRecorder`. When set, they replace the estimates from waypoints:
    // distance skips the gaps while paused, and elevation comes from the barometer.
    var recordedDistance: CLLocationDistance?
    var recordedElevationGain: Double?
    var recordedElevationLoss: Double?
    /// Recording time without pauses.
    var activeDuration: TimeInterval?
    var steps: Int?
    /// From a saved session, where the individual heart-rate samples are not kept.
    var recordedAverageHeartRate: Double?
    var recordedMaxHeartRate: Double?

    var duration: TimeInterval {
        activeDuration ?? (endTime ?? Date()).timeIntervalSince(startTime)
    }

    var totalDistance: CLLocationDistance {
        if let recordedDistance { return recordedDistance }
        guard waypoints.count > 1 else { return 0 }
        return zip(waypoints, waypoints.dropFirst())
            .reduce(0) { $0 + $1.1.distance(from: $1.0) }
    }

    var elevationGain: Double {
        if let recordedElevationGain { return recordedElevationGain }
        guard waypoints.count > 1 else { return 0 }
        return zip(waypoints, waypoints.dropFirst()).reduce(0) {
            let d = $1.1.altitude - $1.0.altitude
            return $0 + (d > 0 ? d : 0)
        }
    }

    var elevationLoss: Double {
        if let recordedElevationLoss { return recordedElevationLoss }
        guard waypoints.count > 1 else { return 0 }
        return zip(waypoints, waypoints.dropFirst()).reduce(0) {
            let d = $1.0.altitude - $1.1.altitude
            return $0 + (d > 0 ? d : 0)
        }
    }

    var maxAltitude: Double { waypoints.map(\.altitude).max() ?? 0 }
    var minAltitude: Double { waypoints.map(\.altitude).min() ?? 0 }

    /// The fastest GPS speed reading. GPS speed is smoothed, so it can read below the average
    /// over the whole session; the average is then used, so the maximum is never shown lower.
    var maxSpeed: Double {
        let fastest = waypoints.compactMap { $0.speed > 0 ? $0.speed : nil }.max() ?? 0
        return max(fastest, averageSpeed)
    }

    var averageSpeed: Double {
        duration > 0 ? totalDistance / duration : 0
    }

    var coordinates: [CLLocationCoordinate2D] {
        waypoints.map(\.coordinate)
    }

    /// The route split at pauses.
    var routeSegments: [[CLLocationCoordinate2D]] {
        guard !routePoints.isEmpty else { return [coordinates] }
        var result: [[CLLocationCoordinate2D]] = []
        var lastSegment: Int?
        for point in routePoints {
            let coordinate = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
            if point.segment == lastSegment {
                result[result.count - 1].append(coordinate)
            } else {
                result.append([coordinate])
                lastSegment = point.segment
            }
        }
        return result
    }

    // MARK: - Health data (from Apple Watch via HealthKit)

    var heartRateSamples: [(date: Date, bpm: Double)] = []
    var activeCalories: Double = 0

    var averageHeartRate: Double? {
        if let recordedAverageHeartRate { return recordedAverageHeartRate }
        guard !heartRateSamples.isEmpty else { return nil }
        return heartRateSamples.map(\.bpm).reduce(0, +) / Double(heartRateSamples.count)
    }

    var maxHeartRate: Double? {
        recordedMaxHeartRate ?? heartRateSamples.map(\.bpm).max()
    }

    var minHeartRate: Double? {
        heartRateSamples.map(\.bpm).min()
    }
}
