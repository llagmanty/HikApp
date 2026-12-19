import SwiftData
import SwiftUI
import MapKit

/// Route map and stats, shared by the review screen after a session and the history detail screen.
struct SummaryContent: View {
    let session: HikingSession
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic

    var body: some View {
        VStack(spacing: 24) {
            routeMap
            VStack(spacing: 22) {
                MetricGroup(title: "Overview") {
                    MetricCard(label: "Distance", value: session.totalDistance.formattedDistance(units))
                    MetricCard(label: "Moving Time", value: session.duration.formattedDuration)
                    MetricCard(label: "Avg Pace", value: session.averageSpeed.formattedPace(units))
                    if let steps = session.steps {
                        MetricCard(label: "Steps", value: steps.formatted())
                    }
                }
                MetricGroup(title: "Elevation") {
                    MetricCard(label: "Gain", value: session.elevationGain.formattedElevation(units), systemImage: "arrow.up.right")
                    MetricCard(label: "Loss", value: session.elevationLoss.formattedElevation(units), systemImage: "arrow.down.right")
                    MetricCard(label: "Highest Point", value: session.maxAltitude.formattedElevation(units), systemImage: "mountain.2")
                }
                MetricGroup(title: "Speed") {
                    MetricCard(label: "Average", value: session.averageSpeed.formattedSpeed(units))
                    MetricCard(label: "Max", value: session.maxSpeed.formattedSpeed(units))
                }
                if session.averageHeartRate != nil || session.activeCalories > 0 {
                    MetricGroup(title: "Body") {
                        if let avg = session.averageHeartRate {
                            MetricCard(label: "Avg Heart Rate", value: "\(Int(avg)) bpm", systemImage: "heart.fill", tint: .red)
                        }
                        if let maxHR = session.maxHeartRate {
                            MetricCard(label: "Max Heart Rate", value: "\(Int(maxHR)) bpm", systemImage: "heart.fill", tint: .red)
                        }
                        if session.activeCalories > 0 {
                            MetricCard(label: "Active Calories", value: String(format: "%.0f kcal", session.activeCalories), systemImage: "flame.fill", tint: .orange)
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private var routeMap: some View {
        RouteMapView(coordinates: session.coordinates, segments: session.routeSegments)
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal)
            .padding(.top, 4)
            .accessibilityLabel("Route map")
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
        .padding(.horizontal)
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
                VStack(spacing: 20) {
                    SessionKindPicker(kind: $kind)
                    SummaryContent(session: session)
                    privacyNote
                }
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom) { actions }
            .navigationTitle(session.startTime.formatted(date: .abbreviated, time: .omitted))
            .navigationBarTitleDisplayMode(.large)
            .background(Color.appBackground.ignoresSafeArea())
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

    private var actions: some View {
        VStack(spacing: 10) {
            Button {
                onSave(kind)
                savedCount += 1
                dismiss()
            } label: {
                Text("Save \(kind.title)")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)

            Button("Discard", role: .destructive) {
                showDiscardConfirm = true
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .background(.bar)
    }

    private var privacyNote: some View {
        Label("Saved only on this iPhone. Nothing is uploaded.", systemImage: "lock.shield.fill")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal)
    }
}

/// A saved session from history.
struct SessionDetailView: View {
    @Bindable var session: Session
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                SessionKindPicker(kind: $session.kind)
                SummaryContent(session: session.summary)
                if session.healthWorkoutID != nil {
                    Label("Saved to Apple Health", systemImage: "heart.text.square.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 24)
        }
        .navigationTitle(session.startDate.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
        .background(Color.appBackground.ignoresSafeArea())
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
