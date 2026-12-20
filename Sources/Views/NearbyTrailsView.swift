import CoreLocation
import MapKit
import SwiftUI

/// Trails, parks and national parks near you, from Apple Maps (Miguel's choice, Dec 20: Apple's own
/// map service, the same one that draws the map; no account, nothing stored). Tapping one shows it on
/// the Home map with Apple's place card.
struct NearbyTrailsView: View {
    let center: CLLocationCoordinate2D?
    let onPick: (MKMapItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @State private var state: LoadState = .loading
    @State private var filter: Filter = .trails

    enum LoadState {
        case loading
        case loaded([MKMapItem])
        case failed(String)
    }

    enum Filter: String, CaseIterable, Identifiable {
        case trails = "Trails"
        case parks = "Parks"
        var id: Self { self }

        var categories: [MKPointOfInterestCategory] {
            switch self {
            case .trails: [.hiking]
            case .parks: [.nationalPark, .park]
            }
        }
    }

    /// How far around you to look. Apple returns the best matches in that area.
    static let radius: CLLocationDistance = 20_000

    var body: some View {
        NavigationStack {
            content
                .topoBackground(opacity: 0.25)
                .navigationTitle("Nearby")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .principal) {
                        Picker("Show", selection: $filter) {
                            ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 200)
                    }
                }
        }
        .task(id: filter) { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ProgressView("Looking around you…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView("Nothing to show", systemImage: "figure.hiking", description: Text(message))
        case .loaded(let items) where items.isEmpty:
            ContentUnavailableView(
                filter == .trails ? "No trails found nearby" : "No parks found nearby",
                systemImage: filter == .trails ? "figure.hiking" : "tree",
                description: Text(filter == .trails
                    ? "Apple Maps has no trails listed within \(Self.radius.formattedDistance(units)). Try Parks, or move the map and look again later."
                    : "Apple Maps has no parks listed within \(Self.radius.formattedDistance(units)).")
            )
        case .loaded(let items):
            List {
                Section {
                    ForEach(items, id: \.self) { item in
                        Button {
                            dismiss()
                            onPick(item)
                        } label: {
                            TrailRow(item: item, distance: distance(to: item), units: units)
                        }
                        .listRowBackground(Color.cardBackground)
                    }
                } footer: {
                    Text("From Apple Maps, within \(Self.radius.formattedDistance(units)) of you. Tap one to see it on the map.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    private func distance(to item: MKMapItem) -> CLLocationDistance? {
        guard let center else { return nil }
        let here = CLLocation(latitude: center.latitude, longitude: center.longitude)
        let there = item.location
        return here.distance(from: there)
    }

    private func load() async {
        guard let center else {
            state = .failed("HikApp needs your location to look for trails near you.")
            return
        }
        state = .loading
        let request = MKLocalPointsOfInterestRequest(center: center, radius: Self.radius)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: filter.categories)
        do {
            let response = try await MKLocalSearch(request: request).start()
            let here = CLLocation(latitude: center.latitude, longitude: center.longitude)
            state = .loaded(response.mapItems.sorted {
                here.distance(from: $0.location) < here.distance(from: $1.location)
            })
        } catch let error as MKError where error.code == .placemarkNotFound {
            state = .loaded([])
        } catch {
            state = .failed("Apple Maps couldn't be reached. Check the connection and try again.")
        }
    }
}

private struct TrailRow: View {
    let item: MKMapItem
    let distance: CLLocationDistance?
    let units: UnitSystem

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 38, height: 38)
                .background(Palette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name ?? "Unnamed")
                    .font(.body)
                    .foregroundStyle(Palette.primary)
                    .lineLimit(2)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.secondary.opacity(0.6))
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var category: MKPointOfInterestCategory? { item.pointOfInterestCategory }

    private var symbol: String {
        switch category {
        case .hiking?: "figure.hiking"
        case .nationalPark?: "mountain.2"
        default: "tree"
        }
    }

    private var detail: String {
        let kind = switch category {
        case .hiking?: "Trail"
        case .nationalPark?: "National park"
        default: "Park"
        }
        guard let distance else { return kind }
        return "\(kind) · \(distance.formattedDistance(units)) away"
    }
}
