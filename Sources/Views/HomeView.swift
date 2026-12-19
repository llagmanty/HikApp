import SwiftData
import SwiftUI
import CoreLocation

struct HomeView: View {
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var weatherManager: WeatherManager
    @Environment(SessionRecorder.self) private var recorder
    @State private var showingActiveHike = false
    @State private var unfinished: SessionCheckpoint?
    @State private var recoveredSession: HikingSession?
    @State private var showingHistory = false
    @State private var showingSettings = false
    @State private var showingStats = false
    @Environment(\.modelContext) private var context
    @Query(sort: \Session.startDate, order: .reverse) private var sessions: [Session]
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @AppStorage(WeatherManager.enabledKey) private var weatherEnabled = true

    var body: some View {
        ZStack(alignment: .bottom) {
            // Muted map fills the screen; a soft fade at the bottom keeps the controls readable.
            HomeMapBackground(coordinate: locationManager.currentLocation?.coordinate)
                .ignoresSafeArea()
            LinearGradient(
                colors: [Color.appBackground.opacity(0), Color.appBackground.opacity(0.85)],
                startPoint: .center,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            bottomSection
        }
        .overlay(alignment: .topLeading) {
            WeatherWidget(
                temperature: weatherManager.temperature,
                symbolName: weatherManager.symbolName,
                isFetching: weatherManager.isFetching
            )
            .padding(.leading, 20)
            .padding(.top, 8)
            .opacity(weatherEnabled && (weatherManager.temperature != nil || weatherManager.isFetching) ? 1 : 0)
        }
        .task(id: WeatherRequest(location: locationManager.currentLocation, enabled: weatherEnabled)) {
            guard weatherEnabled else {
                weatherManager.clear()
                return
            }
            guard let loc = locationManager.currentLocation else { return }
            await weatherManager.fetchIfNeeded(for: loc)
        }
        .fullScreenCover(isPresented: $showingActiveHike) {
            ActiveHikeView()
                .modelContext(context)
                .environment(recorder)
                .environmentObject(locationManager)
                .environmentObject(healthKitManager)
                .environmentObject(weatherManager)
        }
        .fullScreenCover(item: $recoveredSession) { session in
            SummaryView(session: session) { kind in
                SessionArchive.save(session, kind: kind, context: context, health: healthKitManager)
            } onDiscard: {}
        }
        .sheet(isPresented: $showingHistory) {
            HistoryView()
                .modelContext(context)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .modelContext(context)
                .environment(recorder)
                .environmentObject(healthKitManager)
                .environmentObject(weatherManager)
        }
        .sheet(isPresented: $showingStats) {
            StatsView()
                .modelContext(context)
        }
        .overlay(alignment: .topTrailing) {
            GlassEffectContainer {
                HStack(spacing: 10) {
                    circleButton("History", systemImage: "clock.arrow.circlepath") { showingHistory = true }
                    circleButton("Stats", systemImage: "chart.bar.fill") { showingStats = true }
                    circleButton("Settings", systemImage: "gearshape") { showingSettings = true }
                }
            }
            .padding(.trailing, 20)
            .padding(.top, 4)
        }
        .onChange(of: locationManager.authorizationStatus) { _, status in
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                showingActiveHike = true
            }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.showActiveSession) { _, show in
            showingActiveHike = show
        }
        #endif
        .onAppear {
            // Back on screen with a session still running (for example after the phone was locked).
            if recorder.isActive { showingActiveHike = true }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.showHistory) { _, show in
            showingHistory = show
        }
        .onChange(of: TourDriver.shared.showSettings) { _, show in
            showingSettings = show
        }
        .onChange(of: TourDriver.shared.showStats) { _, show in
            showingStats = show
        }
        #endif
        .task {
            locationManager.refreshLocation()
            unfinished = recorder.unfinishedCheckpoint()
        }
        .alert(
            "Unfinished session",
            isPresented: Binding(get: { unfinished != nil }, set: { if !$0 { unfinished = nil } }),
            presenting: unfinished
        ) { checkpoint in
            Button("Finish") {
                recoveredSession = recorder.finishRecovered(checkpoint)
            }
            Button("Discard", role: .destructive) {
                SessionCheckpointStore.delete(at: recorder.checkpointURL)
            }
        } message: { checkpoint in
            Text("A session started \(checkpoint.startDate.formatted(date: .abbreviated, time: .shortened)) was interrupted. Finish it to see the summary up to \(checkpoint.savedAt.formatted(date: .omitted, time: .shortened)), or discard it.")
        }
    }

    private func circleButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 48, height: 48)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
    }

    // MARK: - Bottom

    private var bottomSection: some View {
        VStack(spacing: 14) {
            // Before the first save, say where data goes; after that, show the week.
            if sessions.isEmpty {
                privacyBadge
            } else {
                thisWeekCard
            }
            startButton
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var startButton: some View {
        Button(action: handleStart) {
            Label("Start", systemImage: "play.fill")
                .font(.title3.bold())
                .frame(maxWidth: .infinity, minHeight: 60)
                .contentShape(Capsule())
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .tint(.accentColor)
        .accessibilityHint("Starts recording a hike or walk.")
    }

    private var thisWeekCard: some View {
        let week = StatsCalculator.summary(of: sessions.map(\.stat), period: .week, containing: Date())
        return Button {
            showingStats = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    EyebrowLabel("This week")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                HStack(alignment: .firstTextBaseline) {
                    weekValue(week.distance.formattedDistance(units), label: "Distance")
                    Spacer()
                    weekValue(week.movingTime.formattedHoursMinutes, label: "Time")
                    Spacer()
                    weekValue("\(week.count)", label: week.count == 1 ? "Session" : "Sessions")
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityHint("Opens Stats")
    }

    private func weekValue(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MetricText(value, size: 22)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var privacyBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(Color.accentColor)
            Text("No login · No cloud · Saved only on this iPhone")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: Capsule())
    }

    // MARK: - Actions

    private func handleStart() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestPermission()
        case .denied, .restricted:
            break
        default:
            showingActiveHike = true
        }
    }
}

#Preview {
    HomeView()
        .environment(SessionRecorder())
        .environmentObject(LocationManager())
        .environmentObject(HealthKitManager())
        .environmentObject(WeatherManager())
}

/// Identifies a weather lookup, so it runs again when the location or the Weather switch changes.
private struct WeatherRequest: Equatable {
    let location: CLLocation?
    let enabled: Bool
}
