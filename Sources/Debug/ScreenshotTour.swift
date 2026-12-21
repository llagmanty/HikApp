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
    var expandIsland = false
    /// Fills the Stop ring to this fraction, as if held.
    var holdRing: Double = 0
    /// Pins a hint under the state in the recording panel.
    var finishHint: String?
    /// Shows sample weather (the simulator can't reach WeatherKit).
    var sampleWeather = false
    var scrollStatsToEnd = false
    /// Shows the start screen, held open, for this landmark.
    var showWelcome = false
    /// Goes straight to Home: the real start screen now runs 30 seconds, longer than a tour waits.
    var skipStart = false
    var welcomeLandmark: Landmark = .cnTower
    var welcomeFirstLaunch = true
    /// The moving-map demo: where the replayed walk is now, and which way it's heading.
    var replayLocation: CLLocation?
    var replayCourse: CLLocationDirection = 0
    /// Trails nearby: open the list, pick a tab, open the first open data trail, download it, show it.
    var showNearby = false
    /// The Hiker Hub, open over Home.
    var showHub = false
    /// Pushes this screen inside the Hiker Hub (nil: back to the hub).
    var hubPush: HubDestination?
    /// Pushes Trails & Parks, then the trail card for the first Apple Maps result for this search.
    var hubPlaceQuery: String?
    /// Shows the sample precipitation forecast (the simulator can't reach WeatherKit).
    var samplePrecipitation = false
    /// Types this into the Trails & Parks search field.
    var nearbyQuery: String?
    /// Opens the trail card for the first Apple Maps result for this search.
    var showPlaceQuery: String?
    var nearbyFilter: String?
    var openFirstOpenTrail = false
    var downloadOpenTrail = false
    var showSavedTrail = false
    /// Where the Nearby list looks when the simulator has no location.
    var tourCenter: CLLocationCoordinate2D?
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

    /// Every screen, in metric: home, recording (compact, expanded, paused), summary, history, detail, stats, settings.
    static let defaultSteps: [Step] = [
        Step(name: "01-home", wait: 6.5) { _, context in
            TourDriver.shared.sampleWeather = true
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
            seededSessions = seedHistory(in: context)
        },
        Step(name: "02-recording", wait: 3.5) { recorder, _ in
            TourDriver.shared.showActiveSession = true
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                recorder.debugReplay(sampleRoute())
            }
        },
        Step(name: "03-island-open", wait: 1.5) { _, _ in
            TourDriver.shared.expandIsland = true
        },
        Step(name: "04-paused", wait: 1.5) { recorder, _ in
            TourDriver.shared.expandIsland = false
            recorder.pause()
        },
        Step(name: "05-summary", wait: 5.0) { _, _ in
            TourDriver.shared.finishActiveSession = true
        },
        Step(name: "06-history", wait: 2.5) { _, _ in
            TourDriver.shared.finishActiveSession = false
            TourDriver.shared.showActiveSession = false
            Task {
                try? await Task.sleep(for: .seconds(1))
                TourDriver.shared.showHistory = true
            }
        },
        Step(name: "07-detail", wait: 3.0) { _, _ in
            TourDriver.shared.openFirstSession = true
        },
        Step(name: "08-stats", wait: 2.5) { _, _ in
            TourDriver.shared.showHistory = false
            TourDriver.shared.openFirstSession = false
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                TourDriver.shared.showStats = true
            }
        },
        Step(name: "09-settings", wait: 2.5) { _, _ in
            TourDriver.shared.showStats = false
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                TourDriver.shared.showSettings = true
            }
        },
    ]

    /// Every state of the active session: recording, island open, holding Stop, the tap hint,
    /// paused, paused with the island open, and the summary after Finish.
    static let activeSteps: [Step] = [
        Step(name: "01-recording", wait: 3.5) { recorder, _ in
            TourDriver.shared.sampleWeather = true
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
            TourDriver.shared.showActiveSession = true
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                recorder.debugReplay(sampleRoute())
            }
        },
        Step(name: "02-island-open", wait: 1.5) { _, _ in
            TourDriver.shared.expandIsland = true
        },
        Step(name: "03-holding-stop", wait: 1.2) { _, _ in
            TourDriver.shared.expandIsland = false
            TourDriver.shared.holdRing = 0.6
            TourDriver.shared.finishHint = "Keep holding to finish"
        },
        Step(name: "04-tap-hint", wait: 1.0) { _, _ in
            TourDriver.shared.holdRing = 0
            TourDriver.shared.finishHint = "Hold the stop button to finish"
        },
        Step(name: "05-paused", wait: 1.5) { recorder, _ in
            TourDriver.shared.finishHint = nil
            recorder.pause()
        },
        Step(name: "06-paused-island-open", wait: 1.5) { _, _ in
            TourDriver.shared.expandIsland = true
        },
        Step(name: "07-summary", wait: 5.0) { _, _ in
            TourDriver.shared.expandIsland = false
            TourDriver.shared.finishActiveSession = true
        },
    ]

    /// Stats, week and month, top and bottom of each.
    static let statsSteps: [Step] = [
        Step(name: "01-week", wait: 6.5) { _, context in
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
            seededSessions = seedHistory(in: context)
            Task {
                try? await Task.sleep(for: .seconds(1))
                TourDriver.shared.showStats = true
            }
        },
        Step(name: "02-week-lower", wait: 1.2) { _, _ in
            TourDriver.shared.scrollStatsToEnd = true
        },
        Step(name: "03-month", wait: 1.5) { _, _ in
            TourDriver.shared.scrollStatsToEnd = false
            TourDriver.shared.statsPeriod = .month
        },
        Step(name: "04-month-lower", wait: 1.2) { _, _ in
            TourDriver.shared.scrollStatsToEnd = true
        },
    ]

    /// The start screen: first launch at the CN Tower, then later launches near New York and Paris.
    static let welcomeSteps: [Step] = [
        Step(name: "01-first-launch", wait: 9) { _, _ in
            TourDriver.shared.welcomeLandmark = .cnTower
            TourDriver.shared.welcomeFirstLaunch = true
            TourDriver.shared.showWelcome = true
        },
        Step(name: "02-later-brooklyn", wait: 9) { _, _ in
            TourDriver.shared.welcomeLandmark = Landmark.pick(near: CLLocation(latitude: 40.68, longitude: -73.94))
            TourDriver.shared.welcomeFirstLaunch = false
        },
        Step(name: "03-later-versailles", wait: 9) { _, _ in
            TourDriver.shared.welcomeLandmark = Landmark.pick(near: CLLocation(latitude: 48.80, longitude: 2.13))
        },
    ]

    /// The start screen as it looks after using the app in each of these places (Miguel's list).
    static let cities: [(name: String, latitude: Double, longitude: Double)] = [
        ("01-new-york", 40.7128, -74.0060), ("02-miami", 25.7617, -80.1918), ("03-bogota", 4.7110, -74.0721),
        ("04-tokyo", 35.6762, 139.6503), ("05-montreal", 45.5019, -73.5674), ("06-vancouver", 49.2827, -123.1207),
        ("07-madrid", 40.4168, -3.7038), ("08-boston", 42.3601, -71.0589), ("09-ottawa", 45.4215, -75.6972),
        ("10-newmarket", 44.0592, -79.4613),
    ]

    static let citySteps: [Step] = cities.map { city in
        Step(name: city.name, wait: 10) { _, _ in
            TourDriver.shared.welcomeLandmark = Landmark.pick(near: CLLocation(latitude: city.latitude, longitude: city.longitude))
            TourDriver.shared.welcomeFirstLaunch = false
            TourDriver.shared.showWelcome = true
        }
    }

    /// Home with its one button, then the Hiker Hub open over it.
    static let hubSteps: [Step] = [
        Step(name: "01-home", wait: 6.5) { _, context in
            TourDriver.shared.sampleWeather = true
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
            seededSessions = seedHistory(in: context)
            TourDriver.shared.tourCenter = CLLocationCoordinate2D(latitude: 43.93, longitude: -79.60)
        },
        Step(name: "02-hub", wait: 2) { _, _ in
            TourDriver.shared.showHub = true
        },
        Step(name: "03-trails", wait: 8) { _, _ in TourDriver.shared.hubPush = .trails },
        Step(name: "03b-trail-card", wait: 10) { _, _ in TourDriver.shared.hubPlaceQuery = "Oak Ridges Trail Happy Valley" },
        Step(name: "03c-search", wait: 3) { _, _ in
            TourDriver.shared.hubPlaceQuery = nil
            TourDriver.shared.nearbyQuery = nil
            TourDriver.shared.samplePrecipitation = false
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                TourDriver.shared.nearbyQuery = "side"
            }
        },
        Step(name: "04-history", wait: 2.5) { _, _ in TourDriver.shared.hubPush = .history },
        Step(name: "05-stats", wait: 2.5) { _, _ in TourDriver.shared.hubPush = .stats },
        Step(name: "06-settings", wait: 2.5) { _, _ in TourDriver.shared.hubPush = .settings },
    ]

    /// Settings, top, with the appearance choice.
    static let settingsSteps: [Step] = [
        Step(name: "01-settings", wait: 5) { _, _ in
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            Task {
                try? await Task.sleep(for: .seconds(1))
                TourDriver.shared.showSettings = true
            }
        },
    ]

    /// The precipitation animation on Home, the hub card, and the full map.
    static let precipitationSteps: [Step] = [
        Step(name: "01-home", wait: 5) { _, _ in
            TourDriver.shared.sampleWeather = true
            TourDriver.shared.tourCenter = CLLocationCoordinate2D(latitude: 43.6465, longitude: -79.4637)
            TourDriver.shared.samplePrecipitation = true
        },
        Step(name: "02-home-later", wait: 2.5) { _, _ in },
        Step(name: "03-hub", wait: 2) { _, _ in TourDriver.shared.showHub = true },
        Step(name: "04-map", wait: 4) { _, _ in TourDriver.shared.hubPush = .precipitation },
        Step(name: "05-map-later", wait: 3) { _, _ in },
        Step(name: "06-settings", wait: 2.5) { _, _ in TourDriver.shared.hubPush = .settings },
    ]

    /// The trail card for an Apple Maps trail, with the routes that can be downloaded there.
    static let placeSteps: [Step] = [
        Step(name: "01-card", wait: 12) { _, _ in
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
            SavedTrailStore.shared.deleteAll()
            TourDriver.shared.tourCenter = CLLocationCoordinate2D(latitude: 43.93, longitude: -79.60)
            TourDriver.shared.showPlaceQuery = "Oak Ridges Trail Happy Valley"
        },
    ]

    /// Trails nearby with open data, around the Oak Ridges Moraine north of Vaughan.
    static let trailSteps: [Step] = [
        Step(name: "01-list", wait: 12) { _, _ in
            savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
            UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
            SavedTrailStore.shared.deleteAll()
            TourDriver.shared.tourCenter = CLLocationCoordinate2D(latitude: 43.93, longitude: -79.60)
            TourDriver.shared.showNearby = true
        },
        Step(name: "02-detail", wait: 2.5) { _, _ in
            TourDriver.shared.openFirstOpenTrail = true
        },
        Step(name: "03-downloaded", wait: 8) { _, _ in
            TourDriver.shared.downloadOpenTrail = true
        },
        Step(name: "04-saved", wait: 2.5) { _, _ in
            TourDriver.shared.openFirstOpenTrail = false
            TourDriver.shared.nearbyFilter = NearbyTrailsView.Filter.saved.rawValue
        },
        Step(name: "05-on-map", wait: 7) { _, _ in
            TourDriver.shared.showSavedTrail = true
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
        // A folder name starting with "active" runs the active-session states.
        let chosen = folderName.hasPrefix("active") ? activeSteps
            : folderName.hasPrefix("stats") ? statsSteps
            : folderName.hasPrefix("welcome") ? welcomeSteps
            : folderName.hasPrefix("cities") ? citySteps
            : folderName.hasPrefix("trails") ? trailSteps
            : folderName.hasPrefix("hub") ? hubSteps
            : folderName.hasPrefix("place") ? placeSteps
            : folderName.hasPrefix("precip") ? precipitationSteps
            : folderName.hasPrefix("settings") ? settingsSteps
            : steps
        if !folderName.hasPrefix("welcome"), !folderName.hasPrefix("cities") {
            TourDriver.shared.skipStart = true
        }
        let folder = root.appendingPathComponent(folderName.isEmpty ? "latest" : folderName)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if folderName.hasPrefix("moving") {
            Task { @MainActor in await recordMovingDemo(recorder: recorder, to: folder) }
            return
        }
        Task { @MainActor in
            for step in chosen {
                step.before?(recorder, context)
                try? await Task.sleep(for: .seconds(step.wait))
                // The start screen is always dark, so the cities need one capture each.
                let styles: [UIUserInterfaceStyle] = folderName.hasPrefix("cities") ? [.dark] : [.dark, .light]
                for style in styles {
                    setStyle(style)
                    // Long enough for the map to load tiles in the new style.
                    try? await Task.sleep(for: .milliseconds(2_200))
                    capture(to: folder.appendingPathComponent("\(step.name)-\(style == .dark ? "dark" : "light").png"))
                }
                AppTheme.stored.apply()
                if step.name == "01-first-launch" {
                    let frames = folder.appendingPathComponent("walk")
                    try? FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
                    await captureFrames(count: 30, every: 0.05, to: frames)
                }
            }
            recorder.discard()
            TourDriver.shared.showActiveSession = false
            TourDriver.shared.showHistory = false
            TourDriver.shared.openFirstSession = false
            TourDriver.shared.showStats = false
            TourDriver.shared.showSettings = false
            TourDriver.shared.statsPeriod = .week
            TourDriver.shared.scrollSettingsToEnd = false
            TourDriver.shared.expandIsland = false
            TourDriver.shared.holdRing = 0
            TourDriver.shared.finishHint = nil
            TourDriver.shared.finishActiveSession = false
            TourDriver.shared.scrollStatsToEnd = false
            TourDriver.shared.showWelcome = false
            TourDriver.shared.welcomeLandmark = .cnTower
            TourDriver.shared.welcomeFirstLaunch = true
            TourDriver.shared.showNearby = false
            TourDriver.shared.showHub = false
            TourDriver.shared.showPlaceQuery = nil
            TourDriver.shared.hubPush = nil
            TourDriver.shared.hubPlaceQuery = nil
            TourDriver.shared.nearbyFilter = nil
            TourDriver.shared.openFirstOpenTrail = false
            TourDriver.shared.downloadOpenTrail = false
            TourDriver.shared.showSavedTrail = false
            TourDriver.shared.tourCenter = nil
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

    /// The moving-map demo: starts a session, then walks the sample route point by point (faster than
    /// real time, with real timestamps) while the map follows heading-up, saving a frame at each step.
    @MainActor
    static func recordMovingDemo(recorder: SessionRecorder, to folder: URL) async {
        savedUnits = UserDefaults.standard.string(forKey: UnitSystem.storageKey)
        UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
        setStyle(.dark)
        TourDriver.shared.sampleWeather = true
        // After the start screen has gone.
        try? await Task.sleep(for: .seconds(4.5))
        TourDriver.shared.showActiveSession = true
        try? await Task.sleep(for: .seconds(2))

        let route = sampleRoute()
        recorder.debugSetStartDate(route[0].timestamp)
        let warmUp = 26
        for (index, location) in route.enumerated() {
            recorder.debugHandle(location)
            if index > 0 {
                TourDriver.shared.replayCourse = RouteGeometry.bearing(from: route[index - 1].coordinate, to: location.coordinate)
            }
            TourDriver.shared.replayLocation = location
            if index < warmUp { continue }
            if index == warmUp {
                // Let the map settle and load tiles at the first position.
                try? await Task.sleep(for: .seconds(3))
            }
            try? await Task.sleep(for: .milliseconds(160))
            captureFrame(to: folder.appendingPathComponent(String(format: "frame-%03d.jpg", index - warmUp)))
            if index - warmUp >= 80 { break }
        }

        TourDriver.shared.replayLocation = nil
        TourDriver.shared.showActiveSession = false
        TourDriver.shared.sampleWeather = false
        recorder.discard()
        UserDefaults.standard.set(savedUnits, forKey: UnitSystem.storageKey)
        setStyle(.unspecified)
        try? Data("done".utf8).write(to: folder.appendingPathComponent("DONE"))
    }

    /// The whole screen at 1×, as a JPEG, for an animation.
    private static func captureFrame(to url: URL) {
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try? image.jpegData(compressionQuality: 0.85)?.write(to: url)
    }

    /// Quick frames of the middle of the screen, for a short clip of an animation.
    /// Each file name carries its time in milliseconds since the first frame.
    static func captureFrames(count: Int, every interval: Double, to folder: URL) async {
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let rect = CGRect(x: 0, y: window.bounds.height * 0.42, width: window.bounds.width, height: window.bounds.height * 0.34)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let start = Date()
        for index in 0..<count {
            let elapsed = Int(Date().timeIntervalSince(start) * 1_000)
            let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { _ in
                _ = window.drawHierarchy(in: window.bounds.offsetBy(dx: 0, dy: -rect.minY), afterScreenUpdates: true)
            }
            let name = String(format: "frame-%02d-%05d.jpg", index, elapsed)
            try? image.jpegData(compressionQuality: 0.9)?.write(to: folder.appendingPathComponent(name))
            try? await Task.sleep(for: .seconds(interval))
        }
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
