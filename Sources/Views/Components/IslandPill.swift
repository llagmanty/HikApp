import SwiftUI

/// The black pill at the top of the active session. Compact: time and distance.
/// Tap: it springs open into a panel with the rest of the stats, then folds back
/// on tap or after a few seconds. With Reduce Motion it fades instead.
struct IslandPill: View {
    let recorder: SessionRecorder
    let heartRate: Double?
    let calories: Double
    let temperature: String?
    let units: UnitSystem

    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var animation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.7)
    }

    private var contentTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92, anchor: .top))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = recorder.activeDuration(at: context.date)
            let time = seconds.formattedDuration
            ZStack {
                if expanded {
                    expandedContent(time: time, seconds: seconds)
                        .transition(contentTransition)
                } else {
                    compactContent(time: time, seconds: seconds)
                        .transition(contentTransition)
                }
            }
            .padding(.leading, expanded ? 22 : 8)
            .padding(.trailing, expanded ? 22 : 20)
            .padding(.vertical, expanded ? 20 : 0)
            .frame(minWidth: 210, maxWidth: expanded ? .infinity : nil, minHeight: 52)
            // Same see-through surface as the recording panel at the bottom.
            .glassSurface(radius: 26)
        }
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onTapGesture { toggle() }
        .task(id: expanded) {
            // Fold back on its own after a few seconds.
            guard expanded else { return }
            #if DEBUG && targetEnvironment(simulator)
            if TourDriver.shared.expandIsland { return }
            #endif
            guard (try? await Task.sleep(for: .seconds(6))) != nil else { return }
            withAnimation(animation) { expanded = false }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.expandIsland) { _, open in
            withAnimation(animation) { expanded = open }
        }
        #endif
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(expanded ? "Hides the details." : "Shows pace, elevation, heart rate and more.")
        .accessibilityAction { toggle() }
    }

    private func toggle() {
        withAnimation(animation) { expanded.toggle() }
    }

    // MARK: - Compact

    /// Like the reference's "North Field" label: a round badge, a title, and an italic line under it
    /// with one value in lime.
    private func compactContent(time: String, seconds: Double) -> some View {
        let pace = (seconds > 0 ? recorder.distance / seconds : 0).formattedPace(units)
        let effort = currentEffort
        return HStack(spacing: 12) {
            statusBadge
            VStack(alignment: .leading, spacing: 1) {
                Text(time)
                    .font(.system(size: 18, weight: .medium).monospacedDigit())
                    .foregroundStyle(Palette.primary)
                HStack(spacing: 6) {
                    Text(recorder.distance.formattedDistance(units))
                        .foregroundStyle(Palette.secondary)
                    // The pace takes the colour of the current effort, as the route does.
                    Text(recorder.state == .paused ? "Paused" : pace)
                        .foregroundStyle(recorder.state == .paused ? Palette.caution : effortColor(effort))
                }
                .font(.caption.italic().monospacedDigit())
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.vertical, 6)
    }

    /// The effort of the latest stretch of the route, as coloured on the map.
    private var currentEffort: Effort? {
        EffortProfile(points: recorder.points).latest
    }

    private func effortColor(_ effort: Effort?) -> Color {
        effort.map(Palette.effort) ?? Palette.lime
    }

    /// A ring with the activity inside; amber pause sign when paused.
    private var statusBadge: some View {
        ZStack {
            Circle()
                .strokeBorder(Palette.edge, lineWidth: 1)
                .background(Circle().fill(.white.opacity(0.06)))
            if recorder.state == .paused {
                Image(systemName: "pause.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.caution)
                    .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            } else {
                Image(systemName: "figure.hiking")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(effortColor(currentEffort))
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityLabel(recorder.state == .paused ? "Paused" : "Recording")
    }

    // MARK: - Expanded

    private func expandedContent(time: String, seconds: Double) -> some View {
        let averageSpeed = seconds > 0 ? recorder.distance / seconds : 0
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(time)
                        .font(.system(size: 44, weight: .light).monospacedDigit())
                        .foregroundStyle(Palette.primary)
                    EyebrowLabel(recorder.state == .paused ? "Paused" : "Moving time",
                                 color: recorder.state == .paused ? Palette.caution : nil)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    MetricText(recorder.distance.formattedDistance(units), size: 30)
                    EyebrowLabel("Distance")
                }
            }

            Rectangle().fill(Palette.hairline).frame(height: 1)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 16) {
                GridRow {
                    cell("Pace", averageSpeed.formattedPace(units))
                    cell("Climbed", recorder.elevation.gain.formattedElevation(units))
                    cell("Steps", recorder.steps.formatted())
                }
                GridRow {
                    cell("Heart rate", heartRate.map { "\(Int($0)) bpm" } ?? "– bpm", tint: heartRate == nil ? nil : Palette.alert)
                    cell("Calories", calories > 0 ? String(format: "%.0f kcal", calories) : "– kcal")
                    cell("Weather", temperature ?? "–")
                }
            }
        }
    }

    private func cell(_ label: String, _ value: String, tint: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MetricText(value, size: 21)
            EyebrowLabel(label, color: tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
