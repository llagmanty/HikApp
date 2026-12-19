import SwiftData
import SwiftUI
import MapKit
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
                statusBanner
                Spacer()
                controlPanel
            }
        }
        .overlay(alignment: .topLeading) {
            if WeatherManager.isEnabled && (weatherManager.temperature != nil || weatherManager.isFetching) {
                WeatherWidget(
                    temperature: weatherManager.temperature,
                    symbolName: weatherManager.symbolName,
                    isFetching: weatherManager.isFetching
                )
                .padding(.leading, 16)
                .padding(.top, 110)
            }
        }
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

    // MARK: - Status banner

    private var statusBanner: some View {
        HStack(spacing: 16) {

            // Left: timer (recording time, without pauses)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(recorder.activeDuration(at: context.date).formattedDuration)
                            .font(.system(size: 28, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                    }

                    if recorder.state == .paused {
                        Text("Paused")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    } else {
                        // Accent bar
                        LinearGradient(
                            colors: [Color(red: 0.45, green: 0.20, blue: 0.95),
                                     Color(red: 0.25, green: 0.45, blue: 1.00)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 80, height: 3)
                        .clipShape(Capsule())
                    }
                }
            }

            Spacer()

            // Center: heart rate
            if let hr = healthKitManager.currentHeartRate {
                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.red)
                            .font(.caption)
                        Text("\(Int(hr))")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                    }
                    Text("BPM")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            // Right: step count
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(recorder.steps)")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                Text("Steps")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(0.6)
        )
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    // MARK: - Control panel

    private var controlPanel: some View {
        VStack(spacing: 14) {
            statsRow
            buttonRow
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(0.6)
        )
        .padding(.horizontal, 14)
        .padding(.bottom, 24)
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            StatTile(label: "Distance", value: recorder.distance.formattedDistance(units), icon: "map")
            StatTile(label: "Elev. Gain", value: recorder.elevation.gain.formattedElevation(units), icon: "arrow.up.right")
            StatTile(label: "Speed", value: recorder.currentSpeed.formattedSpeed(units), icon: "speedometer")
            if healthKitManager.activeCalories > 0 {
                StatTile(label: "Calories", value: String(format: "%.0f", healthKitManager.activeCalories), icon: "flame.fill")
            }
            if let temp = weatherManager.temperature {
                StatTile(label: "Temp", value: temp.formatted(units), icon: weatherManager.symbolName)
            }
        }
    }

    private var buttonRow: some View {
        HStack(spacing: 12) {
            Button(action: togglePause) {
                Label(
                    recorder.state == .paused ? "Resume" : "Pause",
                    systemImage: recorder.state == .paused ? "play.fill" : "pause.fill"
                )
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(recorder.state == .paused ? Color.green : Color.orange)
                .foregroundStyle(.white)
                .clipShape(Capsule())
            }

            HoldToFinishButton(action: finishSession)
        }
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
