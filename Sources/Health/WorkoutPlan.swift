import CoreLocation
import Foundation
import HealthKit

/// What will be written to Apple Health for one saved session. Plain values, so it can be tested
/// without HealthKit.
nonisolated struct WorkoutPlan: Sendable {
    var activityType: HKWorkoutActivityType
    var start: Date
    var end: Date
    /// Metres walked, saved as a distance sample linked to the workout.
    var distance: Double
    /// Kilocalories, saved as an active energy sample linked to the workout, when measured.
    var activeEnergy: Double?
    /// Metres climbed, saved in the workout's metadata.
    var elevationAscended: Double
    /// The route, in time order.
    var route: [CLLocation]

    init(summary: HikingSession, kind: SessionKind) {
        activityType = kind == .walk ? .walking : .hiking
        start = summary.startTime
        end = summary.endTime ?? summary.startTime.addingTimeInterval(summary.duration)
        distance = summary.totalDistance
        activeEnergy = summary.activeCalories > 0 ? summary.activeCalories : nil
        elevationAscended = summary.elevationGain
        let points = summary.routePoints.isEmpty
            ? summary.waypoints
            : summary.routePoints.map(\.location)
        route = points.sorted { $0.timestamp < $1.timestamp }
    }

    var metadata: [String: Any] {
        [
            HKMetadataKeyIndoorWorkout: false,
            HKMetadataKeyElevationAscended: HKQuantity(unit: .meter(), doubleValue: elevationAscended),
        ]
    }

    /// The route in batches; HealthKit takes route data in pieces.
    func routeBatches(size: Int = 500) -> [[CLLocation]] {
        stride(from: 0, to: route.count, by: size).map { Array(route[$0..<min($0 + size, route.count)]) }
    }
}
