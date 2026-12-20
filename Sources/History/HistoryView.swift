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

    var body: some View {
        HStack(spacing: 14) {
            RouteThumbnail(points: session.route)
                .frame(width: 52, height: 52)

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

/// The route's shape, drawn from the stored points. No map tiles, so nothing is fetched.
struct RouteThumbnail: View {
    let points: [TrackPoint]

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 8
            let lats = points.map(\.latitude), lons = points.map(\.longitude)
            guard points.count > 1, let minLat = lats.min(), let maxLat = lats.max(),
                  let minLon = lons.min(), let maxLon = lons.max() else { return }
            // Keep the shape's proportions (longitude degrees shrink away from the equator).
            let lonScale = cos(((minLat + maxLat) / 2) * .pi / 180)
            let width = max((maxLon - minLon) * lonScale, 1e-9), height = max(maxLat - minLat, 1e-9)
            let scale = min((size.width - 2 * inset) / width, (size.height - 2 * inset) / height)
            let offsetX = (size.width - width * scale) / 2, offsetY = (size.height - height * scale) / 2
            func position(_ p: TrackPoint) -> CGPoint {
                CGPoint(x: offsetX + (p.longitude - minLon) * lonScale * scale,
                        y: offsetY + (maxLat - p.latitude) * scale)
            }
            var path = Path()
            var lastSegment: Int?
            for point in points {
                if point.segment == lastSegment { path.addLine(to: position(point)) } else { path.move(to: position(point)) }
                lastSegment = point.segment
            }
            context.stroke(path, with: .color(Palette.accent.opacity(0.3)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(Palette.primary), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .background(Palette.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        .accessibilityHidden(true)
    }
}
