import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(SessionRecorder.self) private var recorder
    @Environment(\.modelContext) private var context
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    /// The start screen shows on every launch: the full welcome the first time, then a short version
    /// (Miguel's decision, in place of the HIG's no-splash advice). Not while a session is recording.
    @State private var showStart = true
    private let firstLaunch = !UserDefaults.standard.bool(forKey: "hasSeenWelcome")
    /// The landmark near where the app was last used, or the CN Tower.
    private let landmark = Landmark.pick(near: Landmark.lastPlace())

    var body: some View {
        Group {
            if let tour = tourStart {
                WelcomeView(landmark: tour.landmark, firstLaunch: tour.firstLaunch) { }
                    .id(tour.landmark.name + String(tour.firstLaunch))
            } else if showStart && !recorder.isActive && !tourSkipsStart {
                WelcomeView(landmark: landmark, firstLaunch: firstLaunch) {
                    hasSeenWelcome = true
                    withAnimation(.easeInOut(duration: 0.5)) {
                        showStart = false
                    }
                }
            } else {
                HomeView()
            }
        }
        .tint(Palette.accent)
        #if DEBUG && targetEnvironment(simulator)
        .task { ScreenshotTour.runIfRequested(recorder: recorder, context: context) }
        #endif
    }

    private var tourSkipsStart: Bool {
        #if DEBUG && targetEnvironment(simulator)
        TourDriver.shared.skipStart
        #else
        false
        #endif
    }

    private var tourStart: (landmark: Landmark, firstLaunch: Bool)? {
        #if DEBUG && targetEnvironment(simulator)
        let driver = TourDriver.shared
        return driver.showWelcome ? (driver.welcomeLandmark, driver.welcomeFirstLaunch) : nil
        #else
        return nil
        #endif
    }
}
