import CoreLocation
import MapKit
import SwiftUI

/// Trails, parks and national parks near you (Miguel's choices, Dec 20 2026):
/// - From Apple Maps: tapping one shows it on the Home map with Apple's place card.
/// - From open government data (Ontario Trail Network, Parks Canada): only names and lengths are
///   looked up; a trail's route is downloaded when you choose Download, then kept on this iPhone.
/// - Saved: the trails you downloaded, available without a connection.
struct NearbyTrailsView: View {
    let center: CLLocationCoordinate2D?
    /// Pushed inside the Hiker Hub: no navigation stack of its own and no Done; picking something
    /// closes the whole hub with `close`.
    var embedded = false
    var close: (() -> Void)? = nil
    /// Inside the hub: "Show on Map" in a trail's card (the hub closes, the map flies there).
    var onShowPlace: ((MKMapItem) -> Void)? = nil
    let onPick: (MKMapItem) -> Void
    let onShowSaved: (SavedTrail) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @State private var state: LoadState = .loading
    @State private var filter: Filter = .trails
    @State private var openTrails: OpenState = .loading
    @State private var store = SavedTrailStore.shared
    @State private var path: [OpenTrail] = []
    /// The search field (Miguel, Dec 20 2026): narrows what's listed by name, association or
    /// manager. It searches what's already here, so it adds no lookups of its own.
    @State private var query = ""

    enum LoadState {
        case loading
        case loaded([MKMapItem])
        case failed(String)
    }

    enum OpenState {
        case loading
        case loaded([OpenTrail], failed: [TrailSource])
    }

    enum Filter: String, CaseIterable, Identifiable {
        case trails = "Trails"
        case parks = "Parks"
        case saved = "Saved"
        var id: Self { self }

        var categories: [MKPointOfInterestCategory] {
            switch self {
            case .trails: [.hiking]
            case .parks, .saved: [.nationalPark, .park]
            }
        }
    }

    /// How far around you to look. Apple returns the best matches in that area.
    static let radius: CLLocationDistance = 20_000

    var body: some View {
        Group {
            if embedded {
                page
            } else {
                NavigationStack(path: $path) { page }
            }
        }
        .task(id: filter) {
            guard filter != .saved else { return }
            await load()
        }
        // Open trail data: names and lengths only, looked up once when the list opens.
        .task { await loadOpenTrails() }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.nearbyFilter) { _, raw in
            if let raw, let picked = Filter(rawValue: raw) {
                path = []
                filter = picked
            }
        }
        .onChange(of: TourDriver.shared.nearbyQuery) { _, text in query = text ?? "" }
        .onChange(of: TourDriver.shared.openFirstOpenTrail) { _, open in
            if open, case .loaded(let trails, _) = openTrails, let first = trails.first { path = [first] }
        }
        #endif
    }

    /// The screen itself: in its own navigation stack as a sheet, or pushed inside the Hiker Hub.
    @ViewBuilder private var page: some View {
            content
                .topoBackground(opacity: 0.25)
                .navigationTitle("Trails & Parks")
                // The standard search field, always showing under the bar (Apple's pattern for a
                // list you scan or narrow down).
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                            prompt: "Search trails and parks")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !embedded {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Done") { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .principal) {
                        Picker("Show", selection: $filter) {
                            ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }
                }
                .navigationDestination(for: MKMapItem.self) { item in
                    TrailPlaceView(item: item, userLocation: center, embedded: true,
                                   onShowPlace: { place in
                                       finish()
                                       (onShowPlace ?? onPick)(place)
                                   },
                                   onShowSaved: { saved in
                                       finish()
                                       onShowSaved(saved)
                                   })
                }
                .navigationDestination(for: OpenTrail.self) { trail in
                    OpenTrailDetailView(trail: trail, center: center, store: store) { saved in
                        finish()
                        onShowSaved(saved)
                    }
                }
        }

    @ViewBuilder
    private var content: some View {
        if filter == .saved {
            SavedTrailsList(store: store, units: units, query: trimmedQuery) { trail in
                finish()
                onShowSaved(trail)
            }
        } else if filter == .trails {
            trailsList
        } else {
            appleContent
        }
    }

    /// Apple Maps' trails, then the open data trails you can download.
    private var trailsList: some View {
        List {
            Section {
                switch shownState {
                case .loading:
                    HStack { ProgressView(); Text("Looking around you…").foregroundStyle(Palette.secondary) }
                        .listRowBackground(Color.cardBackground)
                case .failed(let message):
                    Text(message).font(.footnote).foregroundStyle(Palette.secondary)
                        .listRowBackground(Color.cardBackground)
                case .loaded(let items) where items.isEmpty:
                    Text(searching ? "No Apple Maps trails match “\(trimmedQuery)”." : "No Apple Maps trails within \(Self.radius.formattedDistance(units)).")
                        .font(.footnote).foregroundStyle(Palette.secondary)
                        .listRowBackground(Color.cardBackground)
                case .loaded(let items):
                    ForEach(items, id: \.self) { item in
                        placeRow(item)
                            .listRowBackground(Color.cardBackground)
                    }
                }
            } header: {
                Text("Apple Maps")
            }

            Section {
                switch shownOpenTrails {
                case .loading:
                    HStack { ProgressView(); Text("Checking open trail data…").foregroundStyle(Palette.secondary) }
                        .listRowBackground(Color.cardBackground)
                case .loaded(let trails, _) where trails.isEmpty:
                    Text(searching ? "No open data trails match “\(trimmedQuery)”." : "No Ontario Trail Network or Parks Canada trails within \(Self.radius.formattedDistance(units)).")
                        .font(.footnote).foregroundStyle(Palette.secondary)
                        .listRowBackground(Color.cardBackground)
                case .loaded(let trails, _):
                    ForEach(trails) { trail in
                        NavigationLink(value: trail) {
                            OpenTrailRow(trail: trail, distance: center.flatMap { OpenTrailService.distance(from: $0, to: trail) },
                                         units: units, saved: store.isSaved(trail))
                        }
                        .listRowBackground(Color.cardBackground)
                    }
                }
            } header: {
                Text("Open trail data · download to keep")
            } footer: {
                openFooter
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var openFooter: some View {
        var text = "Ontario Trail Network and Parks Canada. Only names and lengths are checked here; a trail's route downloads when you choose Download, and then stays on this iPhone."
        if case .loaded(_, let failed) = openTrails, !failed.isEmpty {
            text = failed.map(\.name).joined(separator: " and ") + " couldn't be reached. " + text
        }
        return Text(text)
    }

    private func loadOpenTrails() async {
        guard let center else {
            openTrails = .loaded([], failed: [])
            return
        }
        openTrails = .loading
        let result = await OpenTrailService.nearby(center: center, radius: Self.radius)
        openTrails = .loaded(result.trails, failed: result.failed)
    }

    @ViewBuilder
    private var appleContent: some View {
        switch shownState {
        case .loading:
            ProgressView("Looking around you…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView("Nothing to show", systemImage: "figure.hiking", description: Text(message))
        case .loaded(let items) where items.isEmpty && searching:
            ContentUnavailableView.search(text: trimmedQuery)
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
                        placeRow(item)
                            .listRowBackground(Color.cardBackground)
                    }
                } footer: {
                    Text("From Apple Maps, within \(Self.radius.formattedDistance(units)) of you. Tap one to see it on the map and the routes you can download there.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    /// An Apple Maps trail or park. Inside the hub it opens the trail card on the same stack, so
    /// the back button returns to this list; on its own it leaves for the map and the card there.
    @ViewBuilder
    private func placeRow(_ item: MKMapItem) -> some View {
        if embedded {
            NavigationLink(value: item) {
                TrailRow(item: item, distance: distance(to: item), units: units, showsChevron: false)
            }
        } else {
            Button {
                finish()
                onPick(item)
            } label: {
                TrailRow(item: item, distance: distance(to: item), units: units)
            }
        }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }
    private var searching: Bool { !trimmedQuery.isEmpty }

    private func matches(_ texts: String?...) -> Bool {
        guard searching else { return true }
        return texts.contains { $0?.localizedStandardContains(trimmedQuery) ?? false }
    }

    /// Apple Maps results narrowed by the search.
    private var shownState: LoadState {
        guard case .loaded(let items) = state else { return state }
        return .loaded(items.filter { matches($0.name) })
    }

    /// Open data trails narrowed by the search (name, association or manager).
    private var shownOpenTrails: OpenState {
        guard case .loaded(let trails, let failed) = openTrails else { return openTrails }
        return .loaded(trails.filter { matches($0.name, $0.manager) }, failed: failed)
    }

    /// Leaves for the map: closes this sheet, or the whole Hiker Hub when pushed inside it.
    private func finish() {
        if let close { close() } else { dismiss() }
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
    /// Off inside a NavigationLink, which draws its own.
    var showsChevron = true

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
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.secondary.opacity(0.6))
            }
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

// MARK: - Open trail data

struct OpenTrailRow: View {
    let trail: OpenTrail
    let distance: CLLocationDistance?
    let units: UnitSystem
    let saved: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: trail.source == .parksCanada ? "mountain.2" : "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 38, height: 38)
                .background(Palette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(trail.name)
                    .font(.body)
                    .foregroundStyle(Palette.primary)
                    .lineLimit(2)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            if saved {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Palette.accent)
                    .accessibilityLabel("Downloaded")
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        var parts: [String] = []
        if let length = trail.length, length > 0 { parts.append(length.formattedDistance(units)) }
        if let distance { parts.append("\(distance.formattedDistance(units)) away") }
        parts.append(trail.manager ?? trail.source.name)
        return parts.joined(separator: " · ")
    }
}

/// One open data trail: what's known about it, and Download (or Show on Map once it's kept).
struct OpenTrailDetailView: View {
    let trail: OpenTrail
    let center: CLLocationCoordinate2D?
    let store: SavedTrailStore
    let onShow: (SavedTrail) -> Void

    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @State private var downloading = false
    @State private var error: String?
    /// The route for the preview: the downloaded one, or a simplified copy fetched when the details
    /// open (Miguel, Dec 20 2026), kept in memory only.
    @State private var preview: PreviewState = .loading

    enum PreviewState {
        case loading
        /// The route, already in effort colours (worked out once, not on every redraw).
        case loaded([TrailRun], TrailEffort.Basis)
        case failed
    }

    private var saved: SavedTrail? { store.trails.first { $0.id == trail.id } }

    private var previewRuns: (runs: [TrailRun], basis: TrailEffort.Basis)? {
        if case .loaded(let runs, let basis) = preview { return (runs, basis) }
        return nil
    }

    var body: some View {
        List {
            Section {
                Group {
                    if let preview = previewRuns {
                        TrailPreviewMap(runs: preview.runs)
                    } else if case .failed = preview {
                        VStack(spacing: 8) {
                            Image(systemName: "map")
                                .font(.title2)
                            Text("The route preview couldn't load.")
                                .font(.footnote)
                            Button("Try Again") { Task { await loadPreview() } }
                                .font(.footnote.weight(.semibold))
                        }
                        .foregroundStyle(Palette.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ProgressView("Loading the route…")
                            .font(.footnote)
                            .foregroundStyle(Palette.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .listRowInsets(EdgeInsets())
                .accessibilityLabel("Route preview of \(trail.name)")
            } footer: {
                if let preview = previewRuns {
                    TrailEffortLegend(basis: preview.basis)
                }
            }
            .listRowBackground(Color.cardBackground)

            Section {
                if let length = trail.length, length > 0 {
                    LabeledContent("Length", value: length.formattedDistance(units))
                }
                if let center, let distance = OpenTrailService.distance(from: center, to: trail) {
                    LabeledContent("From you", value: distance.formattedDistance(units))
                }
                if let manager = trail.manager {
                    LabeledContent("Managed by", value: manager)
                }
                if let uses = trail.uses {
                    LabeledContent("Uses", value: uses)
                }
                if let website = trail.website {
                    Link(destination: website) {
                        Label("Trail website", systemImage: "safari")
                    }
                }
            }
            .listRowBackground(Color.cardBackground)

            Section {
                if let saved {
                    Button {
                        onShow(saved)
                    } label: {
                        Label("Show on Map", systemImage: "map")
                    }
                    Button(role: .destructive) {
                        store.delete(saved)
                    } label: {
                        Label("Remove Download", systemImage: "trash")
                    }
                } else {
                    Button {
                        Task { await download() }
                    } label: {
                        HStack {
                            Label(downloading ? "Downloading…" : "Download Trail", systemImage: "arrow.down.circle")
                            if downloading {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(downloading)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if let error {
                        Text(error).foregroundStyle(.red)
                    }
                    Text(saved == nil
                         ? "Downloading saves the trail's route on this iPhone, so you can see it on the map later, even without a connection."
                         : "Saved on this iPhone \(saved!.savedAt.formatted(date: .abbreviated, time: .omitted)).")
                    Text("From \(trail.source.name). \(trail.source.credit)")
                }
            }
            .listRowBackground(Color.cardBackground)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .topoBackground(opacity: 0.25)
        .navigationTitle(trail.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadPreview() }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.downloadOpenTrail) { _, go in
            if go, saved == nil { Task { await download() } }
        }
        #endif
    }

    /// The downloaded route if it's kept, otherwise a simplified one fetched for the preview.
    private func loadPreview() async {
        let rating = trail.rating
        if let saved {
            let lines = saved.lines
            preview = await Self.colour(lines, rating: rating)
            return
        }
        preview = .loading
        do {
            let lines = try await OpenTrailService.route(trail, simplified: true)
            preview = await Self.colour(lines, rating: rating)
        } catch {
            preview = .failed
        }
    }

    /// Effort colours for a route, worked out off the main thread (a long trail has thousands of points).
    private static func colour(_ lines: [[[Double]]], rating: TrailRating?) async -> PreviewState {
        let (runs, basis) = await Task.detached(priority: .userInitiated) {
            (TrailEffort.runs(lines: lines, rating: rating), TrailEffort.basis(lines: lines, rating: rating))
        }.value
        return .loaded(runs, basis)
    }

    private func download() async {
        downloading = true
        error = nil
        defer { downloading = false }
        do {
            let route = try await OpenTrailService.download(trail)
            try store.save(route)
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "The trail couldn't be downloaded. Try again."
        }
    }
}

/// Downloaded trails, kept on this iPhone.
private struct SavedTrailsList: View {
    let store: SavedTrailStore
    let units: UnitSystem
    var query = ""
    let onShow: (SavedTrail) -> Void

    private var trails: [SavedTrail] {
        query.isEmpty ? store.trails
            : store.trails.filter { $0.name.localizedStandardContains(query) || ($0.manager?.localizedStandardContains(query) ?? false) }
    }

    var body: some View {
        if !query.isEmpty, trails.isEmpty, !store.trails.isEmpty {
            ContentUnavailableView.search(text: query)
        } else if store.trails.isEmpty {
            ContentUnavailableView(
                "No downloaded trails",
                systemImage: "arrow.down.circle",
                description: Text("Open a trail under Trails and choose Download. It stays on this iPhone, ready to use without a connection.")
            )
        } else {
            List {
                Section {
                    ForEach(trails) { trail in
                        Button {
                            onShow(trail)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 17))
                                    .foregroundStyle(Palette.accent)
                                    .frame(width: 38, height: 38)
                                    .background(Palette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(trail.name).font(.body).foregroundStyle(Palette.primary).lineLimit(2)
                                    Text(detail(trail)).font(.footnote).foregroundStyle(Palette.secondary)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "map")
                                    .foregroundStyle(Palette.secondary.opacity(0.7))
                            }
                        }
                        .listRowBackground(Color.cardBackground)
                    }
                    .onDelete { offsets in
                        for index in offsets { store.delete(trails[index]) }
                    }
                } footer: {
                    Text("Kept on this iPhone. Tap one to see it on the map; swipe to remove it.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    private func detail(_ trail: SavedTrail) -> String {
        var parts: [String] = []
        if let length = trail.length, length > 0 { parts.append(length.formattedDistance(units)) }
        parts.append(trail.source.name)
        return parts.joined(separator: " · ")
    }
}

/// Under a route preview: what the colours mean, and where the effort came from.
struct TrailEffortLegend: View {
    let basis: TrailEffort.Basis

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch basis {
            case .elevation:
                HStack(spacing: 12) {
                    ForEach(Effort.allCases, id: \.self) { swatch($0, $0.title) }
                }
                Text("Effort from the climb along the route, at an easy walking pace.")
            case .rating(let rating):
                HStack(spacing: 12) { swatch(rating.effort, rating.title) }
                Text("Parks Canada rates this trail \(rating.title.lowercased()). The route has no elevations, so it's one colour.")
            case .none:
                Text("Effort isn't available for this trail: the open data has no elevations or difficulty rating.")
            }
        }
        .padding(.top, 4)
    }

    private func swatch(_ effort: Effort, _ title: String) -> some View {
        HStack(spacing: 5) {
            Capsule()
                .fill(Palette.effort(effort))
                .frame(width: 14, height: 4)
            Text(title)
        }
        .font(.caption)
    }
}
