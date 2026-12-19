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
                    compactContent(time: time)
                        .transition(contentTransition)
                }
            }
            .padding(.horizontal, expanded ? 22 : 18)
            .padding(.vertical, expanded ? 20 : 0)
            .frame(minWidth: 210, maxWidth: expanded ? .infinity : nil, minHeight: 52)
            .background(.black, in: RoundedRectangle(cornerRadius: expanded ? 34 : 26, style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
            .environment(\.colorScheme, .dark)
        }
        .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .onTapGesture { toggle() }
        .task(id: expanded) {
            // Fold back on its own after a few seconds.
            guard expanded else { return }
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

    private func compactContent(time: String) -> some View {
        HStack(spacing: 12) {
            statusIcon
            Text(time)
                .font(.system(size: 19, weight: .bold).monospacedDigit())
            Capsule()
                .fill(.white.opacity(0.25))
                .frame(width: 1, height: 18)
            Text(recorder.distance.formattedDistance(units))
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder private var statusIcon: some View {
        if recorder.state == .paused {
            Image(systemName: "pause.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.orange)
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                .accessibilityLabel("Paused")
        } else {
            Circle()
                .fill(Color.accentColor)
                .frame(width: 9, height: 9)
                .accessibilityLabel("Recording")
        }
    }

    // MARK: - Expanded

    private func expandedContent(time: String, seconds: Double) -> some View {
        let averageSpeed = seconds > 0 ? recorder.distance / seconds : 0
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    EyebrowLabel(recorder.state == .paused ? "Paused" : "Time",
                                 color: recorder.state == .paused ? .orange : nil)
                    Text(time)
                        .font(.system(size: 38, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    EyebrowLabel("Distance")
                    MetricText(recorder.distance.formattedDistance(units), size: 30)
                        .foregroundStyle(.white)
                }
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 16) {
                GridRow {
                    cell("Avg Pace", averageSpeed.formattedPace(units))
                    cell("Elev. Gain", recorder.elevation.gain.formattedElevation(units))
                    cell("Steps", recorder.steps.formatted())
                }
                GridRow {
                    cell("Heart Rate", heartRate.map { "\(Int($0)) bpm" } ?? "– bpm", tint: heartRate == nil ? nil : .red)
                    cell("Calories", calories > 0 ? String(format: "%.0f kcal", calories) : "– kcal")
                    cell("Temp", temperature ?? "–")
                }
            }
        }
    }

    private func cell(_ label: String, _ value: String, tint: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            EyebrowLabel(label, color: tint)
            MetricText(value, size: 20)
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
