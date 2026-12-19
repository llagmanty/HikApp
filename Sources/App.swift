import SwiftUI

@main
struct HikApp: App {
    @StateObject private var locationManager = LocationManager()
    @StateObject private var healthKitManager = HealthKitManager()
    @StateObject private var weatherManager = WeatherManager()
    @State private var recorder = SessionRecorder()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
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
