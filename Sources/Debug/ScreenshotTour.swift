#if DEBUG && targetEnvironment(simulator)
import CoreLocation
import SwiftUI
import UIKit

/// Lets the screenshot tour open screens that normally need a tap.
@MainActor
@Observable
final class TourDriver {
    static let shared = TourDriver()
    var showActiveSession = false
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
        var before: (@MainActor (SessionRecorder) -> Void)?
    }

    static let defaultSteps: [Step] = [
        Step(name: "01-welcome", wait: 1.2),
        Step(name: "02-home", wait: 6.0),
        Step(name: "03-recording", wait: 3.0) { recorder in
            TourDriver.shared.showActiveSession = true
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                recorder.debugReplay(sampleRoute())
            }
        },
        Step(name: "04-paused", wait: 1.0) { recorder in
            recorder.pause()
        },
    ]

    static func runIfRequested(recorder: SessionRecorder, steps: [Step] = defaultSteps) {
        let flag = root.appendingPathComponent("RUN")
        guard let request = try? String(contentsOf: flag, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(at: flag)
        let folderName = request.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = root.appendingPathComponent(folderName.isEmpty ? "latest" : folderName)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        Task { @MainActor in
            for step in steps {
                step.before?(recorder)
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
            try? Data("done".utf8).write(to: folder.appendingPathComponent("DONE"))
        }
    }

    /// A short loop with some climbing, for showing a route without walking.
    static func sampleRoute() -> [CLLocation] {
        let start = Date().addingTimeInterval(-1_500)
        let center = CLLocationCoordinate2D(latitude: 43.6465, longitude: -79.4637)
        return (0..<120).map { i in
            let t = Double(i) / 120 * 1.6 * .pi
            let lat = center.latitude + 0.0032 * sin(t) + 0.0004 * sin(t * 5)
            let lon = center.longitude + 0.0048 * (1 - cos(t))
            return CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                altitude: 90 + 22 * sin(t * 1.3),
                horizontalAccuracy: 5,
                verticalAccuracy: 4,
                course: -1,
                speed: 1.3,
                timestamp: start.addingTimeInterval(Double(i) * 12)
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
