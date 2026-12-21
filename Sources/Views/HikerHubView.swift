import CoreLocation
import MapKit
import SwiftUI

/// Where the hiker button on Home leads (Miguel, Dec 20 2026): every part of the app other than
/// recording, in one place, so the map keeps a single button instead of a rail of four.
enum HubDestination: Hashable {
    case trails, history, stats, settings, precipitation
}

/// The Hiker Hub: a sheet over the map with one large card per part of the app. Each card says
/// what's there right now. Choosing one pushes that screen inside the hub, with the standard back
/// button ("‹ Hiker Hub") to return, as in Settings and other system apps (Miguel, Dec 20 2026: a
/// back button on every menu). The sheet grows to full height for a pushed screen and returns to
/// its short height on the hub. A swipe down closes the hub from anywhere (Miguel removed Done).
struct HikerHubView: View {
    let sessionCount: Int
    let weekDistance: String
    let downloadedTrails: Int
    let units: UnitSystem
    let mapStyle: MapStyleSetting
    /// Where Trails & Parks looks.
    let center: CLLocationCoordinate2D?
    /// A trail or park picked in Trails & Parks, and a downloaded trail to show; the hub closes first.
    let onPick: (MKMapItem) -> Void
    /// "Show on Map" in a trail's card inside the hub: fly the map there.
    let onShowPlace: (MKMapItem) -> Void
    let onShowSaved: (SavedTrail) -> Void
    let onClose: () -> Void
    /// Opens straight onto this screen (the precipitation label on Home opens the map).
    var initialDestination: HubDestination? = nil

    @State private var path = NavigationPath()
    @State private var precipitation = PrecipitationManager.shared
    @State private var detent: PresentationDetent = HikerHubView.hubHeight

    static let hubHeight = PresentationDetent.height(590)

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                // One column of content with the same 16 pt side margins as Home's panels.
                VStack(spacing: 12) {
                    LazyVGrid(columns: columns, spacing: 12) {
                    HubCard(title: "Trails & Parks", detail: trailsDetail,
                            systemImage: "signpost.right.and.left") { path.append(HubDestination.trails) }
                    HubCard(title: "History", detail: historyDetail,
                            systemImage: "clock.arrow.circlepath") { path.append(HubDestination.history) }
                    HubCard(title: "Stats", detail: "This week · \(weekDistance)",
                            systemImage: "chart.bar") { path.append(HubDestination.stats) }
                    // Precipitation beside Stats (Miguel); Settings full width below.
                    HubCard(title: "Precipitation", detail: precipitationDetail,
                            systemImage: "cloud.rain") { path.append(HubDestination.precipitation) }
                }
                    HubCard(title: "Settings", detail: "\(units.title) · \(mapStyle.title) map",
                            systemImage: "gearshape") { path.append(HubDestination.settings) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .topoBackground(opacity: 0.25)
            .navigationTitle("Hiker Hub")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: HubDestination.self) { destination in
                screen(for: destination)
            }
        }
        .tint(Palette.accent)
        .presentationDetents([Self.hubHeight, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        // Full height for a pushed screen; back on the hub, its short height again.
        .onAppear {
            if let initialDestination, path.isEmpty { path.append(initialDestination) }
        }
        .onChange(of: path.count) { _, count in
            withAnimation(.snappy) { detent = count == 0 ? Self.hubHeight : .large }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.hubPlaceQuery) { _, query in
            guard let query else {
                // Back from the card to Trails & Parks.
                if path.count > 1 { path.removeLast() }
                return
            }
            Task { @MainActor in
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = query
                if let center {
                    request.region = MKCoordinateRegion(center: center, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
                }
                guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return }
                var next = NavigationPath()
                next.append(HubDestination.trails)
                next.append(item)
                path = next
            }
        }
        .onChange(of: TourDriver.shared.hubPush) { _, destination in
            var next = NavigationPath()
            if let destination { next.append(destination) }
            path = next
        }
        #endif
    }

    @ViewBuilder
    private func screen(for destination: HubDestination) -> some View {
        switch destination {
        case .trails:
            NearbyTrailsView(center: center, embedded: true, close: onClose, onShowPlace: onShowPlace,
                             onPick: onPick, onShowSaved: onShowSaved)
        case .history:
            HistoryView(embedded: true)
        case .stats:
            StatsView(embedded: true)
        case .settings:
            SettingsView(embedded: true)
        case .precipitation:
            PrecipitationMapScreen(center: center)
        }
    }

    /// What the precipitation map shows now, in a few words.
    private var precipitationDetail: String {
        guard WeatherManager.isEnabled else { return "Weather is off" }
        guard let forecast = precipitation.forecast else { return "Rain and snow, next 12 hours" }
        guard forecast.hasPrecipitation else { return "Dry for the next 12 hours" }
        guard let first = forecast.firstHereIndex else { return "Rain or snow nearby" }
        if first == 0 { return "Rain or snow now" }
        return "Rain or snow from \(forecast.dates[first].formatted(date: .omitted, time: .shortened))"
    }

    private var trailsDetail: String {
        downloadedTrails == 0 ? "Find trails near you" : "Nearby · \(downloadedTrails) downloaded"
    }

    private var historyDetail: String {
        switch sessionCount {
        case 0: "No hikes saved yet"
        case 1: "1 hike or walk"
        default: "\(sessionCount) hikes and walks"
        }
    }
}

/// One part of the app in the hub: icon, name and what's there now.
private struct HubCard: View {
    let title: String
    let detail: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 40, height: 40)
                    .background(Palette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Spacer(minLength: 14)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Palette.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(2, reservesSpace: true)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            .padding(14)
            .surface(radius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(HubCardStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
    }
}

/// A gentle press: the card dims and settles slightly, like a system button.
private struct HubCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
