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
            .background(Color(UIColor(hex: 0x0B1514)), in: RoundedRectangle(cornerRadius: expanded ? 30 : 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: expanded ? 30 : 26, style: .continuous)
                    .strokeBorder(.white.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
            .environment(\.colorScheme, .dark)
        }
        .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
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

    private func compactContent(time: String) -> some View {
        HStack(spacing: 12) {
            statusIcon
            Text(time)
                .font(.system(size: 19, weight: .medium).monospacedDigit())
                .foregroundStyle(Palette.primary)
            Rectangle()
                .fill(.white.opacity(0.14))
                .frame(width: 1, height: 18)
            MetricText(recorder.distance.formattedDistance(units), size: 17)
        }
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder private var statusIcon: some View {
        if recorder.state == .paused {
            Image(systemName: "pause.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.caution)
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                .accessibilityLabel("Paused")
        } else {
            Circle()
                .fill(Palette.accent)
                .frame(width: 9, height: 9)
                .accessibilityLabel("Recording")
        }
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

            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)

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
