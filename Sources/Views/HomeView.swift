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
    @Environment(\.modelContext) private var context

    var body: some View {
        ZStack(alignment: .bottom) {
            // Blurred map fills the whole screen
            HomeMapBackground(coordinate: locationManager.currentLocation?.coordinate)
                .ignoresSafeArea()
                .blur(radius: 4)

            // Controls sit on a solid surface at the bottom
            bottomSection
        }
        .overlay(alignment: .topTrailing) {
            WeatherWidget(
                temperature: weatherManager.temperature,
                symbolName: weatherManager.symbolName,
                isFetching: weatherManager.isFetching
            )
            .padding(.trailing, 20)
            .padding(.top, 60)
            .opacity(weatherManager.temperature != nil || weatherManager.isFetching ? 1 : 0)
        }
        .task(id: locationManager.currentLocation) {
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
                .environmentObject(healthKitManager)
        }
        .overlay(alignment: .topLeading) {
            GlassEffectContainer {
                HStack(spacing: 12) {
                    circleButton("History", systemImage: "clock.arrow.circlepath") { showingHistory = true }
                    circleButton("Settings", systemImage: "gearshape") { showingSettings = true }
                }
            }
            .padding(.leading, 20)
            .padding(.top, 56)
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
            .font(.title3)
            .frame(width: 48, height: 48)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
    }

    // MARK: - Bottom

    private var bottomSection: some View {
        VStack(spacing: 14) {
            privacyBadge
            startButton
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 48)
    }

    private var startButton: some View {
        Button(action: handleStart) {
            Label("Start Hike", systemImage: "play.fill")
                .font(.title3.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.accentColor)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .green.opacity(0.35), radius: 10, y: 5)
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
        .background(Color(.systemGray6))
        .clipShape(Capsule())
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
