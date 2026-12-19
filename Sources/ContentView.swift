import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(SessionRecorder.self) private var recorder
    @Environment(\.modelContext) private var context
    /// The welcome screen appears on first launch only (HIG: no splash screen on every launch).
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showWelcome = !UserDefaults.standard.bool(forKey: "hasSeenWelcome")

    private var tourWelcome: Bool {
        #if DEBUG && targetEnvironment(simulator)
        TourDriver.shared.showWelcome
        #else
        false
        #endif
    }

    var body: some View {
        Group {
            if showWelcome || tourWelcome {
                WelcomeView {
                    hasSeenWelcome = true
                    withAnimation(.easeInOut(duration: 0.5)) {
                        showWelcome = false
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
}
