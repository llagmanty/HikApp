import CoreLocation
import MapKit
import SwiftUI

/// A trail or park picked from Apple Maps (on the Home map or in Trails nearby).
///
/// Apple Maps knows where a trail is but not its route, so Apple's own place card had nothing to
/// download (Miguel, Dec 20 2026). This card keeps what Apple's card offered (directions, open in
/// Maps) and adds the routes that can be downloaded there: Ontario Trail Network and Parks Canada
/// trails within 2 km of the place, the ones whose names match first. Only names and lengths are
/// looked up when the card opens; a route is downloaded when you choose Download.
struct TrailPlaceView: View {
    let item: MKMapItem
    /// Where you are, for "From you" in a trail's details.
    let userLocation: CLLocationCoordinate2D?
    /// Pushed inside the Hiker Hub (from Trails & Parks): no stack or Done of its own; the system
    /// back button returns to the list.
    var embedded = false
    /// Inside the hub: closes it and flies the Home map to this place.
    var onShowPlace: ((MKMapItem) -> Void)? = nil
    let onShowSaved: (SavedTrail) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @State private var store = SavedTrailStore.shared
    @State private var routes: RoutesState = .loading

    enum RoutesState {
        case loading
        case loaded([OpenTrail], failed: [TrailSource])
    }

    /// How far from the place to look for a matching route.
    static let radius: CLLocationDistance = 2_000

    private var place: CLLocationCoordinate2D { item.location.coordinate }

    var body: some View {
        if embedded {
            page
                .task { await loadRoutes() }
        } else {
            NavigationStack { page }
                .tint(Palette.accent)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .task { await loadRoutes() }
        }
    }

    /// The screen itself: in its own navigation stack as a sheet, or pushed inside the Hiker Hub.
    @ViewBuilder private var page: some View {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.name ?? "Trail")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Palette.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Palette.secondary)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }

                Section {
                    switch routes {
                    case .loading:
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Looking for routes to download…").foregroundStyle(Palette.secondary)
                        }
                    case .loaded(let trails, _) where trails.isEmpty:
                        Label {
                            Text("No downloadable route here yet. Apple Maps shows where this place is, but not its paths.")
                                .font(.subheadline)
                                .foregroundStyle(Palette.secondary)
                        } icon: {
                            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                                .foregroundStyle(Palette.secondary)
                        }
                    case .loaded(let trails, _):
                        ForEach(trails) { trail in
                            NavigationLink(value: trail) {
                                OpenTrailRow(trail: trail,
                                             distance: OpenTrailService.distance(from: place, to: trail),
                                             units: units, saved: store.isSaved(trail))
                            }
                        }
                    }
                } header: {
                    Text("Routes you can download")
                } footer: {
                    Text(routesFooter)
                }
                .listRowBackground(Color.cardBackground)

                Section {
                    if let onShowPlace {
                        Button {
                            onShowPlace(item)
                        } label: {
                            Label("Show on Map", systemImage: "scope")
                        }
                    }
                    Button {
                        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
                    } label: {
                        Label("Directions in Apple Maps", systemImage: "arrow.triangle.turn.up.right.circle")
                    }
                    Button {
                        item.openInMaps()
                    } label: {
                        Label("Open in Apple Maps", systemImage: "map")
                    }
                }
                .listRowBackground(Color.cardBackground)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .topoBackground(opacity: 0.25)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .navigationDestination(for: OpenTrail.self) { trail in
                OpenTrailDetailView(trail: trail, center: userLocation, store: store) { saved in
                    dismiss()
                    onShowSaved(saved)
                }
            }
        }

    private var subtitle: String {
        let kind = switch item.pointOfInterestCategory {
        case .hiking?: "Trail"
        case .nationalPark?: "National park"
        default: "Park"
        }
        guard let userLocation else { return "\(kind) · Apple Maps" }
        let distance = CLLocation(latitude: userLocation.latitude, longitude: userLocation.longitude)
            .distance(from: item.location)
        return "\(kind) · \(distance.formattedDistance(units)) away · Apple Maps"
    }

    private var routesFooter: String {
        var text = "Ontario Trail Network and Parks Canada trails within \(Self.radius.formattedDistance(units)) of this place. Download one to keep its route on this iPhone and see it on the map."
        if case .loaded(_, let failed) = routes, !failed.isEmpty {
            text = failed.map(\.name).joined(separator: " and ") + " couldn't be reached. " + text
        }
        return text
    }

    private func loadRoutes() async {
        let result = await OpenTrailService.nearby(center: place, radius: Self.radius)
        let name = item.name ?? ""
        // Trails whose names share words with the place come first, then the nearest.
        let ranked = result.trails.sorted { a, b in
            let ma = Self.sharedWords(name, a), mb = Self.sharedWords(name, b)
            if ma != mb { return ma > mb }
            let da = OpenTrailService.distance(from: place, to: a) ?? .greatestFiniteMagnitude
            let db = OpenTrailService.distance(from: place, to: b) ?? .greatestFiniteMagnitude
            return da < db
        }
        routes = .loaded(ranked, failed: result.failed)
    }

    /// Words of four letters or more that a place name shares with a trail's name or manager.
    static func sharedWords(_ placeName: String, _ trail: OpenTrail) -> Int {
        func words(_ text: String) -> Set<String> {
            Set(text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 && $0 != "trail" })
        }
        let place = words(placeName)
        return place.intersection(words(trail.name + " " + (trail.manager ?? ""))).count
    }
}
