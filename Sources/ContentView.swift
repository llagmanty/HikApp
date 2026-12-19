import SwiftUI

struct ContentView: View {
    @State private var showWelcome = true

    var body: some View {
        Group {
            if showWelcome {
                WelcomeView {
                    withAnimation(.easeInOut(duration: 0.5)) {
                        showWelcome = false
                    }
                }
            } else {
                HomeView()
            }
        }
        #if DEBUG && targetEnvironment(simulator)
        .task { ScreenshotTour.runIfRequested() }
        #endif
    }
}
