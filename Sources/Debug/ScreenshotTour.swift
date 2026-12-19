#if DEBUG && targetEnvironment(simulator)
import CoreLocation
import SwiftData
import SwiftUI
import UIKit

/// Lets the screenshot tour open screens that normally need a tap.
@MainActor
@Observable
final class TourDriver {
    static let shared = TourDriver()
    var showActiveSession = false
    var finishActiveSession = false
    var showHistory = false
    var showSettings = false
    var openFirstSession = false
    var showStats = false
    var statsPeriod: StatsPeriod = .week
    var scrollSettingsToEnd = false
}

/// Saves screenshots of the app in dark and light mode, for review after each phase.
///
/// Simulator debug builds only. It runs when `Screenshots/RUN` exists in the project folder on the Mac;
/// the file's text names the output folder (for example `phase-1`). The folder is git-ignored.
enum ScreenshotTour {
    static let root = URL(fileURLWithPath: "/Volumes/SCW/Claude/Projects/HikApp/Screenshots")

    struct Step {
        let name: String
        let wait: Double
        var before: (@MainActor (SessionRecorder, ModelContext) -> Void)?
    }

    /// Phase 4: stats, units and settings. Home and Stats in metric, History in imperial.
    static let defaultSteps: [Step] = [
        Step(name: "01-home", wait: 6.5) { _, context in
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
            seededSessions = seedHistory(in: context)
        },
        Step(name: "02-stats-week", wait: 2.0) { _, _ in
            TourDriver.shared.showStats = true
        },
        Step(name: "03-stats-month", wait: 1.5) { _, _ in
            TourDriver.shared.statsPeriod = .month
        },
        Step(name: "04-settings", wait: 2.5) { _, _ in
            TourDriver.shared.showStats = false
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                TourDriver.shared.showSettings = true
            }
        },
        Step(name: "05-settings-end", wait: 1.5) { _, _ in
            TourDriver.shared.scrollSettingsToEnd = true
        },
        Step(name: "06-history-imperial", wait: 2.5) { _, _ in
            TourDriver.shared.showSettings = false
            UserDefaults.standard.set(UnitSystem.imperial.rawValue, forKey: UnitSystem.storageKey)
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                TourDriver.shared.showHistory = true
            }
        },
        Step(name: "07-detail-imperial", wait: 3.0) { _, _ in
            TourDriver.shared.openFirstSession = true
        },
    ]

    /// Phases 1 to 3: recording, summary and history.
    static let recordingSteps: [Step] = [
        Step(name: "01-home", wait: 6.5),
        Step(name: "02-recording", wait: 3.0) { recorder, _ in
            TourDriver.shared.showActiveSession = true
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                recorder.debugReplay(sampleRoute())
            }
        },
        Step(name: "03-summary", wait: 5.0) { _, _ in
            TourDriver.shared.finishActiveSession = true
        },
        Step(name: "04-history", wait: 2.5) { _, context in
            TourDriver.shared.finishActiveSession = false
            TourDriver.shared.showActiveSession = false
            seededSessions = seedHistory(in: context)
            Task {
                try? await Task.sleep(for: .seconds(1))
                TourDriver.shared.showHistory = true
            }
        },
        Step(name: "05-detail", wait: 3.0) { _, _ in
            TourDriver.shared.openFirstSession = true
        },
    ]

    /// The units setting before the tour, put back at the end.
    static var savedUnits: String?

    /// Sample sessions added for the history screenshots, removed again at the end.
    static var seededSessions: [Session] = []

    static func seedHistory(in context: ModelContext) -> [Session] {
        let calendar = Calendar.current
        let now = Date()
        let samples: [(daysAgo: Int, kind: SessionKind, scale: Double)] = [
            (1, .hike, 1.0), (3, .walk, 0.45), (6, .hike, 1.4), (12, .walk, 0.6), (29, .hike, 1.2), (36, .walk, 0.5),
        ]
        return samples.enumerated().map { index, sample in
            let start = calendar.date(byAdding: .day, value: -sample.daysAgo, to: now) ?? now
            let route = sampleRoute(start: start, scale: sample.scale, turn: Double(index) * 0.9)
            var summary = HikingSession(startTime: start, endTime: route.last?.timestamp)
            summary.waypoints = route
            summary.routePoints = route.map { TrackPoint($0, segment: 0) }
            summary.activeDuration = route.last.map { $0.timestamp.timeIntervalSince(start) }
            summary.recordedElevationGain = 60 * sample.scale
            summary.recordedElevationLoss = 58 * sample.scale
            summary.steps = Int(summary.totalDistance / 0.75)
            let session = Session(summary: summary, kind: sample.kind)
            if index == 0 { session.healthWorkoutID = UUID() }
            context.insert(session)
            return session
        }
    }

    static func runIfRequested(recorder: SessionRecorder, context: ModelContext, steps: [Step] = defaultSteps) {
        let flag = root.appendingPathComponent("RUN")
        guard let request = try? String(contentsOf: flag, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(at: flag)
        let folderName = request.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = root.appendingPathComponent(folderName.isEmpty ? "latest" : folderName)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        Task { @MainActor in
            for step in steps {
                step.before?(recorder, context)
                try? await Task.sleep(for: .seconds(step.wait))
                for style in [UIUserInterfaceStyle.dark, .light] {
                    setStyle(style)
                    try? await Task.sleep(for: .milliseconds(700))
                    capture(to: folder.appendingPathComponent("\(step.name)-\(style == .dark ? "dark" : "light").png"))
                }
                setStyle(.unspecified)
            }
            recorder.discard()
            TourDriver.shared.showActiveSession = false
            TourDriver.shared.showHistory = false
            TourDriver.shared.openFirstSession = false
            TourDriver.shared.showStats = false
            TourDriver.shared.showSettings = false
            TourDriver.shared.statsPeriod = .week
            TourDriver.shared.scrollSettingsToEnd = false
            UserDefaults.standard.set(savedUnits, forKey: UnitSystem.storageKey)
            seededSessions.forEach { context.delete($0) }
            seededSessions = []
            try? context.save()
            try? Data("done".utf8).write(to: folder.appendingPathComponent("DONE"))
        }
    }

    /// A short loop with some climbing, for showing a route without walking.
    static func sampleRoute(start: Date = Date().addingTimeInterval(-1_500), scale: Double = 1, turn: Double = 0) -> [CLLocation] {
        let center = CLLocationCoordinate2D(latitude: 43.6465, longitude: -79.4637)
        return (0..<120).map { i in
            let t = Double(i) / 120 * 1.6 * .pi
            let dy = scale * (0.0032 * sin(t) + 0.0004 * sin(t * 5))
            let dx = scale * 0.0048 * (1 - cos(t))
            let lat = center.latitude + dy * cos(turn) - dx * 0.7 * sin(turn)
            let lon = center.longitude + dx * cos(turn) + dy * 1.4 * sin(turn)
            return CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                altitude: 90 + 22 * sin(t * 1.3),
                horizontalAccuracy: 5,
                verticalAccuracy: 4,
                course: -1,
                speed: 1.3,
                timestamp: start.addingTimeInterval(Double(i) * 12 * scale)
            )
        }
    }

    private static var windows: [UIWindow] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
    }

    private static func setStyle(_ style: UIUserInterfaceStyle) {
        windows.forEach { $0.overrideUserInterfaceStyle = style }
    }

    private static func capture(to url: URL) {
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.screen.scale
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: url)
    }
}

extension SessionRecorder {
    /// Feeds recorded fixes as if they came from GPS, and a matching step count.
    func debugReplay(_ locations: [CLLocation]) {
        if let first = locations.first { debugSetStartDate(first.timestamp) }
        for location in locations { debugHandle(location) }
        debugSetSteps(Int(distance / 0.75))
    }
}
#endif
