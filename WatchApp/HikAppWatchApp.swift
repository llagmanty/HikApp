import HealthKit
import SwiftUI
import WatchKit

@main
struct HikAppWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(WorkoutManager.shared)
        }
    }
}

/// Starting on the iPhone opens HikApp here with a workout to run.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { await WorkoutManager.shared.start(configuration: workoutConfiguration) }
    }
}
