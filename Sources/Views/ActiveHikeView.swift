import SwiftData
import SwiftUI
import CoreLocation

struct ActiveHikeView: View {
    @Environment(SessionRecorder.self) private var recorder
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var weatherManager: WeatherManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var isFollowing = true
    @State private var completedSession: HikingSession?
    @State private var showingSummary = false
    @State private var sessionFinished = false
    @State private var pauseToggles = 0
    @State private var finishCount = 0
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic

    var body: some View {
        ZStack(alignment: .bottom) {
            MapViewRepresentable(
                points: recorder.points,
                currentLocation: recorder.currentLocation,
                isFollowing: $isFollowing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                IslandPill(
                    recorder: recorder,
                    heartRate: healthKitManager.currentHeartRate,
                    calories: healthKitManager.activeCalories,
                    temperature: WeatherManager.isEnabled ? weatherManager.temperature?.formatted(units) : nil,
                    units: units
                )
                .padding(.horizontal, 12)
                .padding(.top, 6)
                Spacer()
                controlBar
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if !isFollowing {
                Button("Re-centre", systemImage: "location.fill") { isFollowing = true }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .frame(width: 52, height: 52)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .padding(.trailing, 16)
                    .padding(.bottom, 104)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isFollowing)
        .task(id: recorder.currentLocation) {
            guard let loc = recorder.currentLocation else { return }
            await weatherManager.fetchIfNeeded(for: loc)
        }
        .onAppear(perform: beginSession)
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.finishActiveSession) { _, finish in
            if finish { finishSession() }
        }
        #endif
        .sensoryFeedback(.start, trigger: recorder.startDate)
        .sensoryFeedback(.selection, trigger: pauseToggles)
        .sensoryFeedback(.success, trigger: finishCount)
        .fullScreenCover(isPresented: $showingSummary, onDismiss: {
            if sessionFinished { dismiss() }
        }) {
            if let s = completedSession {
                SummaryView(session: s) { kind in
                    SessionArchive.save(s, kind: kind, context: context, health: healthKitManager)
                    healthKitManager.reset()
                } onDiscard: {
                    healthKitManager.reset()
                }
            }
        }
    }

    // MARK: - Controls

    /// Pause or Resume, and Finish (press and hold), in the bottom third for one-handed use.
    private var controlBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button(action: togglePause) {
                    Label(
                        recorder.state == .paused ? "Resume" : "Pause",
                        systemImage: recorder.state == .paused ? "play.fill" : "pause.fill"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(Capsule())
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .tint(recorder.state == .paused ? .accentColor : nil)

                HoldToFinishButton(action: finishSession)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    // MARK: - Session lifecycle

    private func beginSession() {
        guard recorder.state == .idle else { return }
        recorder.start()
        let startTime = recorder.startDate ?? .now
        #if DEBUG && targetEnvironment(simulator)
        // The screenshot tour should not stop at the Health permission sheet.
        if TourDriver.shared.showActiveSession { return }
        #endif
        guard healthKitManager.isEnabled else { return }
        Task {
            let authorized = await healthKitManager.requestAuthorization()
            if authorized {
                healthKitManager.startObserving(from: startTime)
            }
        }
    }

    private func togglePause() {
        if recorder.state == .paused {
            recorder.resume()
        } else {
            recorder.pause()
        }
        pauseToggles += 1
    }

    private func finishSession() {
        healthKitManager.stopObserving()
        guard var s = recorder.finish() else { return }
        s.heartRateSamples = healthKitManager.heartRateSamples
        s.activeCalories = healthKitManager.activeCalories
        completedSession = s
        sessionFinished = true
        finishCount += 1
        showingSummary = true
    }
}
