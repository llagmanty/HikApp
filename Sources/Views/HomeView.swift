import SwiftData
import SwiftUI
import MapKit
import CoreLocation

struct HomeView: View {
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var weatherManager: WeatherManager
    @Environment(SessionRecorder.self) private var recorder
    @Environment(WatchLink.self) private var watchLink
    @State private var showingActiveHike = false
    @State private var unfinished: SessionCheckpoint?
    @State private var recoveredSession: HikingSession?
    @State private var showingHistory = false
    @State private var showingSettings = false
    @State private var showingStats = false
    /// The Hiker Hub: every screen but recording, pushed inside it with a back button.
    @State private var showingHub = false
    /// Opens the hub straight onto a screen (the precipitation label opens its map).
    @State private var hubStart: HubDestination?
    /// Rain and snow for the next 12 hours, animated on the map (Settings › Precipitation map).
    @State private var precipitation = PrecipitationManager.shared
    @AppStorage(PrecipitationManager.homeKey) private var precipitationOnHome = true
    @State private var precipitationHour = 0
    @Environment(\.scenePhase) private var scenePhase
    /// The map follows you until you move it; Re-centre brings it back.
    @State private var mapFollowing = true
    /// Trails and parks from Apple Maps: the Nearby list, the place the map flies to, and the place
    /// whose Apple Maps card is open.
    @State private var showingNearby = false
    @State private var focusPlace: MKMapItem?
    @State private var selectedPlace: MKMapItem?
    @State private var trailStore = SavedTrailStore.shared
    @State private var shownTrail: SavedTrail?
    @Environment(\.modelContext) private var context
    @Query(sort: \Session.startDate, order: .reverse) private var sessions: [Session]
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @AppStorage(WeatherManager.enabledKey) private var weatherEnabled = true
    @AppStorage(MapStyleSetting.storageKey) private var mapStyle: MapStyleSetting = .satellite

    var body: some View {
        ZStack(alignment: .bottom) {
            // Terrain fills the screen; soft fades at the top and bottom keep the controls readable.
            HomeMapBackground(coordinate: locationManager.currentLocation?.coordinate, style: mapStyle,
                              isFollowing: $mapFollowing, focus: focusPlace,
                              savedTrails: trailStore.trails, focusTrail: shownTrail,
                              precipitation: showsPrecipitation ? precipitation.forecast : nil,
                              precipitationPlays: precipitationVisible,
                              onPrecipitationHour: { precipitationHour = $0 }) { place in
                selectedPlace = place
            }
                .ignoresSafeArea()
                .accessibilityLabel("Map around you")
                .accessibilityHint("Drag to move, pinch to zoom, turn with two fingers, or drag up and down with two fingers to tilt.")
            LinearGradient(
                stops: [
                    .init(color: Palette.background.opacity(0.7), location: 0),
                    .init(color: Palette.background.opacity(0), location: 0.18),
                    .init(color: Palette.background.opacity(0), location: 0.5),
                    .init(color: Palette.background.opacity(0.9), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
            // On satellite imagery the fade uses the dark palette, like the panels over it.
            .overMap(mapStyle)

            VStack(alignment: .trailing, spacing: 10) {
                // A downloaded trail shown on the map: what it is, and a way to put it away.
                if let trail = shownTrail {
                    ShownTrailBanner(trail: trail, units: units) { shownTrail = nil }
                        .padding(.horizontal, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                // Same place and button as on the recording screen: above the panel, on the right.
                if !mapFollowing {
                    RailButton(title: "Re-centre", systemImage: "location.fill") { mapFollowing = true }
                        .padding(.trailing, 16)
                        .transition(.opacity)
                }
                bottomSection
            }
            .overMap(mapStyle)
            .animation(.easeInOut(duration: 0.2), value: mapFollowing)
            .animation(.easeInOut(duration: 0.25), value: shownTrail?.id)
        }
        .overlay(alignment: .top) {
            // The top bar: the Hiker Hub button and the weather, the same height (48 pt), centred on
            // one line and spanning the same 16 pt margins as the panel below.
            HStack(spacing: 8) {
                RailButton(title: "Hiker Hub", systemImage: "figure.hiking", size: 48) {
                    hubStart = nil
                    showingHub = true
                }
                    .accessibilityHint("Trails and parks, history, stats and settings")
                WeatherWidget(
                temperature: weatherManager.temperature,
                symbolName: weatherManager.symbolName,
                isFetching: weatherManager.isFetching,
                condition: weatherManager.condition,
                windSpeed: weatherManager.windSpeed,
                windDirection: weatherManager.windDirection,
                humidity: weatherManager.humidity,
                failed: weatherManager.failed,
                waitingForLocation: locationManager.currentLocation == nil,
                onRetry: {
                    // Tap to try again when it couldn't load.
                    guard let loc = locationManager.currentLocation else { return }
                    Task { await weatherManager.fetchIfNeeded(for: loc) }
                },
                precipitation: precipitationReading,
                onPrecipitationTap: {
                    hubStart = .precipitation
                    showingHub = true
                }
            )
                // Always on Home (Miguel, Dec 20): with readings, or with dashes while they load.
                // Only the Weather switch in Settings hides it.
                .opacity(weatherEnabled ? 1 : 0)
            }
            .overMap(mapStyle)
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
        .task(id: WeatherRequest(location: locationManager.currentLocation, enabled: weatherEnabled)) {
            guard weatherEnabled else {
                weatherManager.clear()
                return
            }
            guard let loc = locationManager.currentLocation else { return }
            await weatherManager.fetchIfNeeded(for: loc)
        }
        // Keeps the readings fresh while Home is open (every 15 minutes), and retries a failed
        // request after a minute. The precipitation forecast refreshes every 30 minutes.
        .task(id: weatherEnabled) {
            guard weatherEnabled else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let loc = locationManager.currentLocation else { continue }
                await weatherManager.fetchIfNeeded(for: loc)
                // Not while a session is recording: the map is hidden and the battery matters more.
                if precipitationOnHome, !showingActiveHike { await precipitation.loadIfNeeded(center: loc.coordinate) }
            }
        }
        // The first precipitation forecast as soon as the location is known.
        .task(id: PrecipitationRequest(hasLocation: locationManager.currentLocation != nil,
                                       enabled: weatherEnabled && precipitationOnHome)) {
            guard weatherEnabled else {
                precipitation.clear()
                return
            }
            guard precipitationOnHome, let loc = locationManager.currentLocation else { return }
            await precipitation.loadIfNeeded(center: loc.coordinate)
        }
        .fullScreenCover(isPresented: $showingActiveHike) {
            ActiveHikeView()
                .modelContext(context)
                .environment(recorder)
                .environment(watchLink)
                .environmentObject(locationManager)
                .environmentObject(healthKitManager)
                .environmentObject(weatherManager)
        }
        .fullScreenCover(item: $recoveredSession) { session in
            SummaryView(session: session) { kind in
                SessionArchive.save(session, kind: kind, context: context, health: healthKitManager)
            } onDiscard: {}
        }
        .sheet(isPresented: $showingHub) {
            let week = StatsCalculator.summary(of: sessions.map(\.stat), period: .week, containing: Date())
            HikerHubView(sessionCount: sessions.count, weekDistance: week.distance.formattedDistance(units),
                         downloadedTrails: trailStore.trails.count, units: units, mapStyle: mapStyle,
                         center: nearbyCenter,
                         onPick: { place in
                             mapFollowing = false
                             focusPlace = place
                             // The trail card, once the hub has slid away.
                             Task { @MainActor in
                                 try? await Task.sleep(for: .milliseconds(450))
                                 selectedPlace = place
                             }
                         },
                         onShowPlace: { place in
                             mapFollowing = false
                             shownTrail = nil
                             focusPlace = place
                         },
                         onShowSaved: { trail in
                             mapFollowing = false
                             focusPlace = nil
                             shownTrail = trail
                         },
                         onClose: { showingHub = false },
                         initialDestination: hubStart)
                .modelContext(context)
                .environment(recorder)
                .environmentObject(healthKitManager)
                .environmentObject(weatherManager)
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
        .sheet(isPresented: $showingNearby) {
            NearbyTrailsView(center: nearbyCenter) { place in
                mapFollowing = false
                focusPlace = place
                // Apple's card for it, once the list has slid away.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    selectedPlace = place
                }
            } onShowSaved: { trail in
                mapFollowing = false
                focusPlace = nil
                shownTrail = trail
            }
        }
        // A trail or park from Apple Maps: directions, and the open data routes there to download.
        .sheet(isPresented: Binding(get: { selectedPlace != nil }, set: { if !$0 { selectedPlace = nil } })) {
            if let place = selectedPlace {
                TrailPlaceView(item: place, userLocation: nearbyCenter) { trail in
                    mapFollowing = false
                    focusPlace = nil
                    shownTrail = trail
                }
            }
        }
        .onChange(of: mapFollowing) { _, following in
            if following {
                focusPlace = nil
                shownTrail = nil
            }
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
        // A session started on the Watch: show it here too.
        .onChange(of: watchLink.startCount) { _, _ in
            if recorder.isActive { showingActiveHike = true }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.showHistory) { _, show in
            showingHistory = show
        }
        .onChange(of: TourDriver.shared.showSettings) { _, show in
            showingSettings = show
        }
        .onChange(of: TourDriver.shared.showPlaceQuery) { _, query in
            guard let query else { return }
            Task { @MainActor in
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = query
                if let center = nearbyCenter {
                    request.region = MKCoordinateRegion(center: center, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
                }
                selectedPlace = try? await MKLocalSearch(request: request).start().mapItems.first
            }
        }
        .onChange(of: TourDriver.shared.samplePrecipitation) { _, on in
            if on { precipitation.useSample(center: nearbyCenter ?? CLLocationCoordinate2D(latitude: 43.6465, longitude: -79.4637)) }
        }
        .onChange(of: TourDriver.shared.showHub) { _, show in
            showingHub = show
        }
        .onChange(of: TourDriver.shared.showNearby) { _, show in
            showingNearby = show
        }
        .onChange(of: TourDriver.shared.showSavedTrail) { _, show in
            guard show, let trail = trailStore.trails.first else { return }
            showingNearby = false
            mapFollowing = false
            shownTrail = trail
        }
        .onChange(of: TourDriver.shared.showStats) { _, show in
            showingStats = show
        }
        .onChange(of: TourDriver.shared.sampleWeather) { _, on in
            if on { weatherManager.debugFill() }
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

    // MARK: - Bottom panel

    /// One panel at the bottom, like Tesar's timeline: the week (or, before the first save,
    /// where data goes), a small bar per day, and Start.
    /// The precipitation reading in the weather widget: the hour the map animation is showing.
    private var precipitationReading: WeatherWidget.PrecipitationReading? {
        guard showsPrecipitation, let forecast = precipitation.forecast else { return nil }
        guard forecast.hasPrecipitation else { return .init(time: "12 h", label: "Dry", wet: false) }
        let time = precipitationHour > 0 && forecast.dates.indices.contains(precipitationHour)
            ? forecast.dates[precipitationHour].formatted(.dateTime.hour())
            : "Now"
        let snowOnly = forecast.snow.joined().allSatisfy { $0 }
        return .init(time: time, label: snowOnly ? "Snow" : "Rain", wet: true)
    }

    /// Whether the Home map is in view, for the precipitation animation: not while a session, the
    /// hub or another sheet covers it, or the app is in the background.
    private var precipitationVisible: Bool {
        scenePhase == .active && !showingActiveHike && !showingHub && !showingHistory && !showingSettings
            && !showingStats && !showingNearby && selectedPlace == nil && recoveredSession == nil
    }

    /// The precipitation animation shows on Home when Weather and "Show on Home map" are on.
    private var showsPrecipitation: Bool { weatherEnabled && precipitationOnHome }

    /// Where Trails nearby looks: you (or, in the screenshot tour, a set place).
    private var nearbyCenter: CLLocationCoordinate2D? {
        #if DEBUG && targetEnvironment(simulator)
        if let center = TourDriver.shared.tourCenter { return center }
        #endif
        return locationManager.currentLocation?.coordinate
    }

    private var bottomSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            if sessions.isEmpty {
                firstRun
            } else {
                thisWeek
            }
            startButton
        }
        .padding(18)
        .glassSurface(radius: 26)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var startButton: some View {
        Button(action: handleStart) {
            Label("Start", systemImage: "play.fill")
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityHint("Starts recording a hike or walk.")
    }

    private var thisWeek: some View {
        let week = StatsCalculator.summary(of: sessions.map(\.stat), period: .week, containing: Date())
        let last = week.interval.end.addingTimeInterval(-1)
        return Button {
            showingStats = true
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("This week")
                            .font(.headline.weight(.regular))
                            .foregroundStyle(Palette.primary)
                        Text("\(week.interval.start.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.footnote.italic())
                            .foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 17, weight: .light))
                        .foregroundStyle(Palette.secondary)
                }
                HStack(alignment: .firstTextBaseline) {
                    weekValue(week.distance.formattedDistance(units), label: "Distance")
                    Spacer()
                    weekValue(week.movingTime.formattedHoursMinutes, label: "Moving time")
                    Spacer()
                    weekValue("\(week.count)", label: week.count == 1 ? "Session" : "Sessions")
                }
                WeekBars(days: week.days)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Stats")
    }

    private func weekValue(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MetricText(value, size: 26)
            EyebrowLabel(label)
        }
    }

    private var firstRun: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ready when you are")
                .font(.headline.weight(.regular))
                .foregroundStyle(Palette.primary)
            Label("No login · No cloud · Saved only on this iPhone", systemImage: "lock")
                .font(.footnote)
                .foregroundStyle(Palette.secondary)
        }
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
    let recorder = SessionRecorder()
    HomeView()
        .environment(recorder)
        .environment(WatchLink(recorder: recorder))
        .environmentObject(LocationManager())
        .environmentObject(HealthKitManager())
        .environmentObject(WeatherManager())
}

/// Identifies a weather lookup, so it runs again when the location or the Weather switch changes.
private struct WeatherRequest: Equatable {
    let location: CLLocation?
    let enabled: Bool
}

/// The downloaded trail the Home map is showing.
private struct ShownTrailBanner: View {
    let trail: SavedTrail
    let units: UnitSystem
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(trail.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.primary)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Hide trail")
        }
        .padding(.leading, 14)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private var detail: String {
        var parts: [String] = []
        if let length = trail.length, length > 0 { parts.append(length.formattedDistance(units)) }
        parts.append("Downloaded · \(trail.source.name)")
        return parts.joined(separator: " · ")
    }
}

/// Starts the first precipitation lookup once the location is known, and again when the
/// settings change.
private struct PrecipitationRequest: Equatable {
    let hasLocation: Bool
    let enabled: Bool
}
