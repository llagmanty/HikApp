import SwiftData
import SwiftUI

/// Route map and stats, shared by the review screen after a session and the history detail screen.
/// Laid out like Tesar's condition panel: three headline cards, a chart, then the details as labelled values.
struct SummaryContent: View {
    let session: HikingSession
    var kind: SessionKind = .hike
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic

    private var trackPoints: [TrackPoint] {
        session.routePoints.isEmpty ? session.waypoints.map { TrackPoint($0, segment: 0) } : session.routePoints
    }

    var body: some View {
        VStack(spacing: 28) {
            RouteMapCard(coordinates: session.coordinates, segments: session.routeSegments, points: session.routePoints, units: units)

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("This \(kind.title.lowercased())", trailing: session.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                HStack(spacing: 8) {
                    MetricCard(label: "Distance", value: session.totalDistance.formattedDistance(units))
                    MetricCard(label: "Moving time", value: session.duration.formattedDuration)
                    MetricCard(label: "Climbed", value: session.elevationGain.formattedElevation(units))
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Elevation", trailing: "\(session.elevationLoss.formattedElevation(units)) down")
                ElevationProfileChart(profile: RouteGeometry.profile(of: trackPoints), units: units)
                    .padding(14)
                    .surface(radius: 14)
            }

            VStack(alignment: .leading, spacing: 14) {
                SectionTitle("Details")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], alignment: .leading, spacing: 16) {
                    KeyValue(label: "Average pace", value: session.averageSpeed.formattedPace(units))
                    KeyValue(label: "Average speed", value: session.averageSpeed.formattedSpeed(units))
                    KeyValue(label: "Top speed", value: session.maxSpeed.formattedSpeed(units))
                    KeyValue(label: "Steps", value: session.steps.map { $0.formatted() } ?? "–")
                    KeyValue(label: "Highest point", value: session.maxAltitude.formattedElevation(units))
                    KeyValue(label: "Lowest point", value: session.minAltitude.formattedElevation(units))
                    KeyValue(label: "Started", value: session.startTime.formatted(date: .omitted, time: .shortened))
                    KeyValue(label: "Finished", value: (session.endTime ?? session.startTime.addingTimeInterval(session.duration)).formatted(date: .omitted, time: .shortened))
                    if let avg = session.averageHeartRate {
                        KeyValue(label: "Average heart rate", value: "\(Int(avg)) bpm")
                    }
                    if let maxHR = session.maxHeartRate {
                        KeyValue(label: "Top heart rate", value: "\(Int(maxHR)) bpm")
                    }
                    if session.activeCalories > 0 {
                        KeyValue(label: "Active calories", value: String(format: "%.0f kcal", session.activeCalories))
                    }
                }
                .padding(16)
                .surface(radius: 14)
            }
        }
        .padding(.horizontal)
    }
}

/// Hike or Walk tag.
struct SessionKindPicker: View {
    @Binding var kind: SessionKind

    var body: some View {
        Picker("Type", selection: $kind) {
            ForEach(SessionKind.allCases) { kind in
                Label(kind.title, systemImage: kind.symbol).tag(kind)
            }
        }
        .pickerStyle(.segmented)
    }
}

/// Shown when a session ends: tag it, then Save to history or Discard.
struct SummaryView: View {
    let session: HikingSession
    let onSave: (SessionKind) -> Void
    let onDiscard: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var kind: SessionKind = .hike
    @State private var showDiscardConfirm = false
    @State private var savedCount = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    SessionKindPicker(kind: $kind)
                        .padding(.horizontal)
                    SummaryContent(session: session, kind: kind)
                    privacyNote
                }
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom) { actions }
            .toolbar(.hidden, for: .navigationBar)
            .topoBackground(opacity: 0.25)
            .interactiveDismissDisabled()
        }
        .sensoryFeedback(.success, trigger: savedCount)
        .confirmationDialog(
            "Discard this session?",
            isPresented: $showDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button("Discard", role: .destructive) {
                onDiscard()
                dismiss()
            }
            Button("Keep", role: .cancel) {}
        } message: {
            Text("The route and stats will be deleted. This can't be undone.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Finished")
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
            Text(session.startTime.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Palette.primary)
            Text(timeRange)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Palette.secondary)
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
    }

    private var timeRange: String {
        let end = session.endTime ?? session.startTime.addingTimeInterval(session.duration)
        return "\(session.startTime.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))"
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button("Discard", role: .destructive) {
                showDiscardConfirm = true
            }
            .buttonStyle(OutlineButtonStyle(color: Palette.alert))
            .frame(width: 120)

            Button("Save \(kind.title)") {
                onSave(kind)
                savedCount += 1
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Palette.background.opacity(0.96).ignoresSafeArea(edges: .bottom))
    }

    private var privacyNote: some View {
        Label("Saved only on this iPhone. Nothing is uploaded.", systemImage: "lock")
            .font(.footnote)
            .foregroundStyle(Palette.tertiary)
            .padding(.horizontal)
    }
}

/// A saved session from history.
struct SessionDetailView: View {
    @Bindable var session: Session
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false
    /// The stored route, decoded once (not again when the Hike/Walk tag changes).
    @State private var summary: HikingSession?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SessionKindPicker(kind: $session.kind)
                    .padding(.horizontal)
                if let summary {
                    SummaryContent(session: summary, kind: session.kind)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 240)
                }
                if session.healthWorkoutID != nil {
                    Label("Saved to Apple Health", systemImage: "heart.text.square")
                        .font(.footnote)
                        .foregroundStyle(Palette.tertiary)
                        .padding(.horizontal)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .task(id: session.id) {
            if summary == nil { summary = session.summary }
        }
        .navigationTitle(session.startDate.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
        .topoBackground(opacity: 0.25)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    showDeleteConfirm = true
                }
            }
        }
        .confirmationDialog(
            "Delete this \(session.kind.title.lowercased())?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                context.delete(session)
                try? context.save()
                dismiss()
            }
        } message: {
            Text(session.healthWorkoutID == nil
                 ? "It will be removed from this iPhone. This can't be undone."
                 : "It will be removed from HikApp on this iPhone. This can't be undone. The workout in Apple Health stays; you can delete it in the Health app.")
        }
    }
}

#Preview {
    SummaryView(session: HikingSession(startTime: .now.addingTimeInterval(-3600), endTime: .now), onSave: { _ in }, onDiscard: {})
}
