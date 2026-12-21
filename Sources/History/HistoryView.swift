import SwiftData
import SwiftUI

/// Saved sessions, grouped by month, newest first.
struct HistoryView: View {
    @Query(sort: \Session.startDate, order: .reverse) private var sessions: [Session]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteAllConfirm = false
    @State private var path: [Session] = []
    /// Pushed inside the Hiker Hub: no navigation stack of its own and no Done (the system back
    /// button returns to the hub).
    let embedded: Bool

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    var body: some View {
        Group {
            if embedded {
                page
            } else {
                NavigationStack(path: $path) { page }
            }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.openFirstSession) { _, open in
            if open, let first = sessions.first { path = [first] }
        }
        #endif
    }

    /// The screen itself: in its own navigation stack as a sheet, or pushed inside the Hiker Hub.
    @ViewBuilder private var page: some View {
            Group {
                if sessions.isEmpty {
                    ContentUnavailableView(
                        "No sessions yet",
                        systemImage: "figure.hiking",
                        description: Text("Hikes and walks you save appear here. They stay on this iPhone.")
                    )
                } else {
                    list
                }
            }
            .topoBackground(opacity: 0.25)
            .navigationTitle("History")
            .navigationDestination(for: Session.self) { SessionDetailView(session: $0) }
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") { dismiss() }
                    }
                }
                if !sessions.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("More", systemImage: "ellipsis") {
                            Button("Delete All Sessions", systemImage: "trash", role: .destructive) {
                                showDeleteAllConfirm = true
                            }
                        }
                    }
                }
            }
            .confirmationDialog(
                "Delete all \(sessions.count) sessions?",
                isPresented: $showDeleteAllConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete All", role: .destructive, action: deleteAll)
            } message: {
                Text("Every saved hike and walk will be removed from HikApp on this iPhone. This can't be undone. Workouts already in Apple Health stay there.")
            }
        }

    private var list: some View {
        List {
            ForEach(Session.groupedByMonth(sessions), id: \.month) { group in
                Section {
                    ForEach(group.sessions) { session in
                        NavigationLink(value: session) {
                            HistoryRow(session: session)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { context.delete(group.sessions[index]) }
                        try? context.save()
                    }
                    .listRowBackground(Color.cardBackground)
                } header: {
                    Text(group.month.formatted(.dateTime.month(.wide).year()))
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func deleteAll() {
        try? context.delete(model: Session.self)
        try? context.save()
    }
}

struct HistoryRow: View {
    let session: Session
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @State private var shape: RouteShape?

    var body: some View {
        HStack(spacing: 14) {
            RouteThumbnail(shape: shape ?? RouteShapeCache.shared.cached(session.id))
                .frame(width: 52, height: 52)
                .task(id: session.id) {
                    shape = await RouteShapeCache.shared.shape(for: session.id, routeData: session.routeData)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(session.startDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.body)
                    .foregroundStyle(Palette.primary)
                Label(session.kind.title, systemImage: session.kind.symbol)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                MetricText(session.distance.formattedDistance(units), size: 22)
                Text(session.movingTime.formattedDuration)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Palette.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A route's outline for a thumbnail: each pause segment as points in a unit square, proportions kept.
/// At most a couple of hundred points, however long the route.
nonisolated struct RouteShape: Sendable {
    var lines: [[CGPoint]]

    static let maximumPoints = 240

    init(points: [TrackPoint]) {
        guard points.count > 1,
              let minLat = points.map(\.latitude).min(), let maxLat = points.map(\.latitude).max(),
              let minLon = points.map(\.longitude).min(), let maxLon = points.map(\.longitude).max() else {
            lines = []
            return
        }
        // Longitude degrees shrink away from the equator.
        let lonScale = cos(((minLat + maxLat) / 2) * .pi / 180)
        let width = max((maxLon - minLon) * lonScale, 1e-9), height = max(maxLat - minLat, 1e-9)
        let scale = 1 / max(width, height)
        let offsetX = (1 - width * scale) / 2, offsetY = (1 - height * scale) / 2
        let step = max(1, Int((Double(points.count) / Double(Self.maximumPoints)).rounded(.up)))
        var result: [[CGPoint]] = []
        var lastSegment: Int?
        for (index, point) in points.enumerated() {
            let isNewSegment = point.segment != lastSegment
            // Keep every step-th point, and always the first and last of each segment.
            let isLastOfSegment = index == points.count - 1 || points[index + 1].segment != point.segment
            guard isNewSegment || isLastOfSegment || index % step == 0 else { continue }
            let position = CGPoint(x: offsetX + (point.longitude - minLon) * lonScale * scale,
                                   y: offsetY + (maxLat - point.latitude) * scale)
            if isNewSegment { result.append([position]) } else { result[result.count - 1].append(position) }
            lastSegment = point.segment
        }
        lines = result
    }

    /// Decodes a stored route (`Session.routeData`) and outlines it.
    init(routeData: Data) {
        self.init(points: (try? JSONDecoder().decode([TrackPoint].self, from: routeData)) ?? [])
    }
}

/// Outlines for the History list, worked out once per session away from the main thread and kept
/// in memory while the app runs (a saved route never changes).
final class RouteShapeCache {
    static let shared = RouteShapeCache()
    private var shapes: [UUID: RouteShape] = [:]

    func cached(_ id: UUID) -> RouteShape? { shapes[id] }

    func shape(for id: UUID, routeData: Data) async -> RouteShape {
        if let shape = shapes[id] { return shape }
        let shape = await Task.detached(priority: .userInitiated) { RouteShape(routeData: routeData) }.value
        shapes[id] = shape
        return shape
    }
}

/// The route's shape, drawn from the stored points. No map tiles, so nothing is fetched.
struct RouteThumbnail: View {
    let shape: RouteShape?

    var body: some View {
        Canvas { context, size in
            guard let shape, !shape.lines.isEmpty else { return }
            let inset: CGFloat = 8
            let side = min(size.width, size.height) - 2 * inset
            let originX = (size.width - side) / 2, originY = (size.height - side) / 2
            var path = Path()
            for line in shape.lines {
                guard let first = line.first else { continue }
                path.move(to: CGPoint(x: originX + first.x * side, y: originY + first.y * side))
                for point in line.dropFirst() {
                    path.addLine(to: CGPoint(x: originX + point.x * side, y: originY + point.y * side))
                }
            }
            context.stroke(path, with: .color(Palette.accent.opacity(0.3)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(Palette.primary), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .background(Palette.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        .accessibilityHidden(true)
    }
}
