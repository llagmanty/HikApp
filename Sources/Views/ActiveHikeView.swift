import SwiftData
import SwiftUI
import CoreLocation

struct ActiveHikeView: View {
    @Environment(SessionRecorder.self) private var recorder
    @Environment(WatchLink.self) private var watchLink
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var weatherManager: WeatherManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @State private var isFollowing = true
    @State private var completedSession: HikingSession?
    @State private var showingSummary = false
    @State private var sessionFinished = false
    @State private var pauseToggles = 0
    @State private var finishCount = 0
    /// Shown under the state while Stop is held, or briefly after a tap that was too short.
    @State private var finishHint: String?
    @State private var hintTask: Task<Void, Never>?
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @AppStorage(MapStyleSetting.storageKey) private var mapStyle: MapStyleSetting = .satellite

    var body: some View {
        ZStack(alignment: .bottom) {
            MapViewRepresentable(
                points: recorder.points,
                currentLocation: recorder.currentLocation,
                isFollowing: $isFollowing,
                units: units,
                style: mapStyle,
                drawsRoute: scenePhase != .background
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                IslandPill(
                    recorder: recorder,
                    // The Watch's live reading when it is connected, otherwise what Health has.
                    heartRate: watchLink.heartRate ?? healthKitManager.currentHeartRate,
                    calories: max(watchLink.activeCalories ?? 0, healthKitManager.activeCalories),
                    temperature: WeatherManager.isEnabled ? weatherManager.temperature?.formatted(units) : nil,
                    units: units
                )
                .padding(.horizontal, 12)
                .padding(.top, 6)
                Spacer()
                controlPanel
            }
            .overMap(mapStyle)
        }
        .overlay(alignment: .bottomTrailing) {
            if !isFollowing {
                RailButton(title: "Re-centre", systemImage: "location.fill") { isFollowing = true }
                    .overMap(mapStyle)
                    .padding(.trailing, 16)
                    .padding(.bottom, 186)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isFollowing)
        .task(id: recorder.currentLocation) {
            guard let loc = recorder.currentLocation else { return }
            await weatherManager.fetchIfNeeded(for: loc)
        }
        .onAppear(perform: beginSession)
        // Keep the Watch's distance the same as the iPhone's.
        .onChange(of: recorder.distance) { _, distance in
            watchLink.share(distance: distance, units: units)
        }
        // The session was ended on the Watch.
        .onChange(of: watchLink.endRequested, initial: true) { _, requested in
            if requested { finishSession() }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.finishActiveSession) { _, finish in
            if finish { finishSession() }
        }
        .onChange(of: TourDriver.shared.finishHint) { _, hint in
            hintTask?.cancel()
            finishHint = hint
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

    /// The panel at the bottom, like Tesar's timeline: a round Pause/Resume button, the state,
    /// Finish (press and hold), and the elevation profile so far. In the bottom third for one-handed use.
    private var controlPanel: some View {
        let paused = recorder.state == .paused
        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                Button(action: togglePause) {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Palette.buttonText)
                        .frame(width: 52, height: 52)
                        .background(Palette.buttonFill, in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(paused ? "Resume" : "Pause")

                VStack(alignment: .leading, spacing: 2) {
                    Text(paused ? "Paused" : "Recording")
                        .font(.headline.weight(.regular))
                        .foregroundStyle(paused ? Palette.caution : Palette.primary)
                    if let finishHint {
                        Text(finishHint)
                            .font(.footnote.italic())
                            .foregroundStyle(Palette.alert)
                            .lineLimit(1)
                            .transition(.opacity)
                    } else if let start = recorder.startDate {
                        Text("Since \(start.formatted(date: .omitted, time: .shortened))")
                            .font(.footnote.italic().monospacedDigit())
                            .foregroundStyle(Palette.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: finishHint)

                Spacer(minLength: 8)

                HoldToFinishButton(
                    onHoldChange: { holding in
                        hintTask?.cancel()
                        finishHint = holding ? "Keep holding to finish" : nil
                    },
                    onReleasedEarly: { showFinishHint() },
                    action: finishSession
                )
            }

            HStack {
                StatusChip(text: paused ? "Paused" : "Recording", color: paused ? Palette.caution : Palette.lime, pulsing: !paused)
                Spacer()
                DetailTag(text: gpsText, systemImage: "location.fill")
            }

            ElevationProfileChart(
                profile: recorder.liveProfile,
                units: units,
                compact: true
            )
        }
        .padding(16)
        .glassSurface(radius: 26)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    /// GPS quality from the last fix's accuracy, as in the reference's "GPS · LTE".
    private var gpsText: String {
        guard let accuracy = recorder.currentLocation?.horizontalAccuracy, accuracy >= 0 else { return "GPS · Searching" }
        switch accuracy {
        case ..<10: return "GPS · Strong"
        case ..<25: return "GPS · Good"
        case ..<50: return "GPS · Fair"
        default: return "GPS · Weak"
        }
    }

    /// A short tap on Stop explains that it has to be held.
    private func showFinishHint() {
        hintTask?.cancel()
        finishHint = "Hold the stop button to finish"
        hintTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            finishHint = nil
        }
    }

    // MARK: - Session lifecycle

    private func beginSession() {
        // Already recording when the session was started on the Watch.
        let startedHere = recorder.state == .idle
        if startedHere { recorder.start() }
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
                // With a Watch, it joins in and gives the heart rate.
                if startedHere { watchLink.startWatchApp() }
            }
        }
    }

    private func togglePause() {
        if recorder.state == .paused {
            recorder.resume()
            watchLink.resume()
        } else {
            recorder.pause()
            watchLink.pause()
        }
        pauseToggles += 1
    }

    private func finishSession() {
        watchLink.endRequested = false
        watchLink.end()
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
