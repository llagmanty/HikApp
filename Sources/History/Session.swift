import CoreLocation
import Foundation
import SwiftData

/// Hike or walk. Chosen on the summary; sets the Apple Health workout type later.
nonisolated enum SessionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case hike, walk

    var id: Self { self }

    var title: String {
        switch self {
        case .hike: "Hike"
        case .walk: "Walk"
        }
    }

    var symbol: String {
        switch self {
        case .hike: "figure.hiking"
        case .walk: "figure.walk"
        }
    }
}

/// A saved hike or walk. Stored only on this iPhone (SwiftData, no CloudKit).
@Model
final class Session {
    @Attribute(.unique) var id: UUID
    var startDate: Date
    var endDate: Date
    var kindRaw: String
    /// Metres.
    var distance: Double
    /// Seconds from start to end, including pauses.
    var duration: Double
    /// Seconds of recording, without pauses.
    var movingTime: Double
    var elevationGain: Double
    var elevationLoss: Double
    var minAltitude: Double
    var maxAltitude: Double
    /// Metres per second.
    var averageSpeed: Double
    var maxSpeed: Double
    var steps: Int
    var averageHeartRate: Double?
    var maxHeartRate: Double?
    var activeCalories: Double?
    /// The route as encoded `TrackPoint`s (latitude, longitude, altitude, time, segment).
    @Attribute(.externalStorage) var routeData: Data
    /// Set when the session is saved to Apple Health (Phase 3).
    var healthWorkoutID: UUID?

    init(summary: HikingSession, kind: SessionKind) {
        let start = summary.startTime
        let end = summary.endTime ?? start.addingTimeInterval(summary.duration)
        id = UUID()
        startDate = start
        endDate = end
        kindRaw = kind.rawValue
        distance = summary.totalDistance
        duration = end.timeIntervalSince(start)
        movingTime = summary.duration
        elevationGain = summary.elevationGain
        elevationLoss = summary.elevationLoss
        minAltitude = summary.minAltitude
        maxAltitude = summary.maxAltitude
        averageSpeed = summary.averageSpeed
        maxSpeed = summary.maxSpeed
        steps = summary.steps ?? 0
        averageHeartRate = summary.averageHeartRate
        maxHeartRate = summary.maxHeartRate
        activeCalories = summary.activeCalories > 0 ? summary.activeCalories : nil
        let route = summary.routePoints.isEmpty
            ? summary.waypoints.map { TrackPoint($0, segment: 0) }
            : summary.routePoints
        routeData = (try? JSONEncoder().encode(route)) ?? Data()
    }

    var kind: SessionKind {
        get { SessionKind(rawValue: kindRaw) ?? .hike }
        set { kindRaw = newValue.rawValue }
    }

    var route: [TrackPoint] {
        (try? JSONDecoder().decode([TrackPoint].self, from: routeData)) ?? []
    }

    /// The same values in the form the summary screen shows.
    var summary: HikingSession {
        let points = route
        var s = HikingSession(startTime: startDate, endTime: endDate)
        s.waypoints = points.map(\.location)
        s.routePoints = points
        s.recordedDistance = distance
        s.recordedElevationGain = elevationGain
        s.recordedElevationLoss = elevationLoss
        s.activeDuration = movingTime
        s.steps = steps
        s.recordedAverageHeartRate = averageHeartRate
        s.recordedMaxHeartRate = maxHeartRate
        s.activeCalories = activeCalories ?? 0
        return s
    }
}

extension Session {
    /// Sessions grouped by calendar month, newest month first.
    static func groupedByMonth(_ sessions: [Session], calendar: Calendar = .current) -> [(month: Date, sessions: [Session])] {
        let groups = Dictionary(grouping: sessions) { session in
            calendar.dateInterval(of: .month, for: session.startDate)?.start ?? session.startDate
        }
        return groups
            .map { (month: $0.key, sessions: $0.value.sorted { $0.startDate > $1.startDate }) }
            .sorted { $0.month > $1.month }
    }
}
