import SwiftData
import SwiftUI
import UIKit

@main
struct HikApp: App {
    @StateObject private var locationManager = LocationManager()
    @StateObject private var healthKitManager = HealthKitManager()
    @StateObject private var weatherManager = WeatherManager()
    @State private var recorder: SessionRecorder
    /// Created at launch, so a workout mirrored from the Watch is picked up even in the background.
    @State private var watchLink: WatchLink
    @State private var history = HistoryStore()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .system

    init() {
        let recorder = SessionRecorder()
        _recorder = State(initialValue: recorder)
        _watchLink = State(initialValue: WatchLink(recorder: recorder))
        // Titles in the same light weight as the numbers.
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 34, weight: .light)]
        bar.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 17, weight: .regular)]
        UISwitch.appearance().onTintColor = .appAccent
    }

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
            .environment(watchLink)
            .environmentObject(locationManager)
            .environmentObject(healthKitManager)
            .environmentObject(weatherManager)
            // Light, Dark or System, from Settings.
            .onAppear { theme.apply() }
            .onChange(of: theme) { _, theme in theme.apply() }
        }
        .onChange(of: scenePhase) { _, phase in
            // Save the session in progress whenever the app leaves the screen.
            if phase != .active { recorder.saveCheckpoint(wait: true) }
        }
    }
}
