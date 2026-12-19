import SwiftData
import SwiftUI

@main
struct HikApp: App {
    @StateObject private var locationManager = LocationManager()
    @StateObject private var healthKitManager = HealthKitManager()
    @StateObject private var weatherManager = WeatherManager()
    @State private var recorder = SessionRecorder()
    @State private var history = HistoryStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if let container = history.container {
                    ContentView()
                        .modelContainer(container)
                } else {
                    // Only while the phone is locked: history is protected until it is unlocked.
                    Color.black.ignoresSafeArea()
                }
            }
            .environment(recorder)
            .environmentObject(locationManager)
            .environmentObject(healthKitManager)
            .environmentObject(weatherManager)
        }
        .onChange(of: scenePhase) { _, phase in
            // Save the session in progress whenever the app leaves the screen.
            if phase != .active { recorder.saveCheckpoint() }
        }
    }
}
