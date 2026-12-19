import Foundation
import SwiftData

/// Saves a finished session: to history on this iPhone, and to Apple Health when that is turned on.
@MainActor
enum SessionArchive {
    static func save(_ summary: HikingSession, kind: SessionKind, context: ModelContext, health: HealthKitManager) {
        let session = Session(summary: summary, kind: kind)
        context.insert(session)
        try? context.save()

        guard health.isEnabled else { return }
        Task {
            // Health may be unavailable or not allowed; the session is already saved either way.
            guard let workoutID = try? await health.saveWorkout(WorkoutPlan(summary: summary, kind: kind)) else { return }
            session.healthWorkoutID = workoutID
            try? context.save()
        }
    }
}
