import HealthKit
import SwiftUI

/// Start, then the session (controls and metrics), then a short summary.
struct WatchRootView: View {
    @Environment(WorkoutManager.self) private var workout

    var body: some View {
        Group {
            switch workout.phase {
            case .idle, .starting: WatchStartView()
            case .running, .paused: WatchSessionView()
            case .ended: WatchFinishedView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: workout.phase)
        #if DEBUG && targetEnvironment(simulator)
        .task { WatchScreenshots.runIfRequested() }
        #endif
    }
}

// MARK: - Start

struct WatchStartView: View {
    @Environment(WorkoutManager.self) private var workout

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "figure.hiking")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(WatchPalette.lime)
                .shadow(color: WatchPalette.lime.opacity(0.6), radius: 8)
                .frame(width: 56, height: 56)
                .background(WatchPalette.card, in: Circle())
                .overlay(Circle().strokeBorder(WatchPalette.lime.opacity(0.35), lineWidth: 1).padding(3))
                .accessibilityHidden(true)
            Text("HikApp")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(WatchPalette.primary)
            if let problem = workout.problem {
                Text(problem)
                    .font(.caption2)
                    .foregroundStyle(WatchPalette.caution)
                    .multilineTextAlignment(.center)
            } else {
                Text("Your iPhone records the route")
                    .font(.caption2.italic())
                    .foregroundStyle(WatchPalette.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 2)
            Button {
                Task { await workout.start() }
            } label: {
                Text(workout.phase == .starting ? "Starting…" : "Start")
                    .font(.headline)
                    .foregroundStyle(WatchPalette.background)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(WatchPalette.primary, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(workout.phase == .starting)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WatchPalette.background.ignoresSafeArea())
    }
}

// MARK: - Session

/// Two pages, as in the Workout app: controls on the left, metrics (the default) on the right.
struct WatchSessionView: View {
    @State private var page = 1

    var body: some View {
        TabView(selection: $page) {
            WatchControlsView { page = 1 }
                .tag(0)
            WatchMetricsView()
                .tag(1)
        }
        .tabViewStyle(.page)
        .background(WatchPalette.background.ignoresSafeArea())
    }
}

struct WatchMetricsView: View {
    @Environment(WorkoutManager.self) private var workout

    var body: some View {
        let paused = workout.phase == .paused
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 6) {
                WatchStatusChip(
                    text: paused ? "Paused" : "Recording",
                    color: paused ? WatchPalette.caution : WatchPalette.lime
                )
                Text(workout.elapsed(at: context.date).formattedDuration)
                    .font(.system(size: 40, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(paused ? WatchPalette.caution : WatchPalette.lime)
                    .shadow(color: (paused ? WatchPalette.caution : WatchPalette.lime).opacity(0.35), radius: 6)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                metric(value: workout.distance.formattedDistance(workout.units), label: "Distance")
                // Side by side when they fit, otherwise one under the other.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { heart; calories }
                    VStack(alignment: .leading, spacing: 2) { heart; calories }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 4)
        }
        .background(WatchPalette.background.ignoresSafeArea())
    }

    private var heart: some View {
        small(icon: "heart.fill", tint: WatchPalette.alert,
              value: workout.heartRate.map { "\(Int($0.rounded()))" } ?? "–", unit: "bpm")
    }

    private var calories: some View {
        small(icon: "flame.fill", tint: WatchPalette.caution,
              value: "\(Int(workout.activeCalories.rounded()))", unit: "kcal")
    }

    private func metric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(size: 26, weight: .light))
                .monospacedDigit()
                .foregroundStyle(WatchPalette.primary)
            Text(label)
                .font(.caption2.italic())
                .foregroundStyle(WatchPalette.secondary)
        }
    }

    private func small(icon: String, tint: Color, value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 20, weight: .light))
                .monospacedDigit()
                .foregroundStyle(WatchPalette.primary)
                .lineLimit(1)
                .fixedSize()
            Text(unit)
                .font(.caption2.italic())
                .foregroundStyle(WatchPalette.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct WatchControlsView: View {
    @Environment(WorkoutManager.self) private var workout
    /// Back to the metrics after a tap, as in the Workout app.
    var showMetrics: () -> Void = {}

    var body: some View {
        let paused = workout.phase == .paused
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                WatchRoundButton(
                    title: paused ? "Resume" : "Pause",
                    systemImage: paused ? "play.fill" : "pause.fill",
                    fill: WatchPalette.primary,
                    iconColor: WatchPalette.background
                ) {
                    paused ? workout.resume() : workout.pause()
                    showMetrics()
                }
                WatchRoundButton(
                    title: "End",
                    systemImage: "stop.fill",
                    fill: WatchPalette.alert,
                    iconColor: .white
                ) {
                    workout.end()
                }
            }
            Text(workout.isMirrored ? "Recording with your iPhone" : "Recording on this Watch")
                .font(.caption2.italic())
                .foregroundStyle(WatchPalette.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WatchPalette.background.ignoresSafeArea())
    }
}

// MARK: - Finished

struct WatchFinishedView: View {
    @Environment(WorkoutManager.self) private var workout

    var body: some View {
        ScrollView {
            WatchFinishedContent()
        }
        .background(WatchPalette.background.ignoresSafeArea())
    }
}

/// The finish screen's content, also drawn on its own for screenshots.
struct WatchFinishedContent: View {
    @Environment(WorkoutManager.self) private var workout

    var body: some View {
        let end = workout.endDate ?? .now
        VStack(alignment: .leading, spacing: 8) {
            WatchStatusChip(text: "Finished", color: WatchPalette.lime)
            Text(workout.elapsed(at: end).formattedDuration)
                .font(.system(size: 34, weight: .light))
                .monospacedDigit()
                .foregroundStyle(WatchPalette.primary)
            Text(workout.distance.formattedDistance(workout.units))
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(WatchPalette.primary)
            Text(message)
                .font(.caption2.italic())
                .foregroundStyle(WatchPalette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                workout.reset()
            } label: {
                Text("Done")
                    .font(.headline)
                    .foregroundStyle(WatchPalette.background)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(WatchPalette.primary, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(.horizontal, 4)
    }

    private var message: String {
        if workout.isMirrored { return "Choose Hike or Walk and save it on your iPhone." }
        if workout.savedToHealth { return "Saved to Apple Health." }
        return workout.problem ?? "Not saved."
    }
}
