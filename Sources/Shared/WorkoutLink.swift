import Foundation
import HealthKit

/// What the iPhone tells the Watch during a shared workout, besides pause, resume and end
/// (which the workout session itself carries between the two devices).
nonisolated struct WorkoutLinkMessage: Codable, Equatable, Sendable {
    /// Distance from the iPhone's GPS route, in metres, so both screens show the same number.
    var distance: Double?
    /// The iPhone's units setting (a `UnitSystem` raw value).
    var units: String?

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    static func decoded(from data: Data) -> WorkoutLinkMessage? {
        try? JSONDecoder().decode(WorkoutLinkMessage.self, from: data)
    }
}

/// The latest live values from a workout builder, as plain numbers that can cross actors.
nonisolated struct LiveReading: Equatable, Sendable {
    var heartRate: Double?
    var activeCalories: Double?
    var distance: Double?

    init(heartRate: Double? = nil, activeCalories: Double? = nil, distance: Double? = nil) {
        self.heartRate = heartRate
        self.activeCalories = activeCalories
        self.distance = distance
    }

    init(builder: HKLiveWorkoutBuilder) {
        heartRate = builder.statistics(for: HKQuantityType(.heartRate))?
            .mostRecentQuantity()?.doubleValue(for: .count().unitDivided(by: .minute()))
        activeCalories = builder.statistics(for: HKQuantityType(.activeEnergyBurned))?
            .sumQuantity()?.doubleValue(for: .kilocalorie())
        distance = builder.statistics(for: HKQuantityType(.distanceWalkingRunning))?
            .sumQuantity()?.doubleValue(for: .meter())
    }
}

/// How a change in the shared workout session affects recording.
nonisolated enum WorkoutLinkEvent: Equatable, Sendable {
    case running, paused, ended

    /// `nil` for states that change nothing (not started yet, preparing).
    init?(_ state: HKWorkoutSessionState) {
        switch state {
        case .running: self = .running
        case .paused: self = .paused
        case .stopped, .ended: self = .ended
        default: return nil
        }
    }
}

/// Carries a value that is not `Sendable` to the main actor, where it is used only from then on.
nonisolated struct MainActorHandoff<Value>: @unchecked Sendable {
    let value: Value
}
