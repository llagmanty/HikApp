#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import UIKit

/// Saves screenshots of whatever the app shows, in dark and light mode, for review after each phase.
///
/// Simulator debug builds only. It runs when `Screenshots/RUN` exists in the project folder on the Mac;
/// the file's text names the output folder (for example `phase-0`). The folder is git-ignored.
enum ScreenshotTour {
    static let root = URL(fileURLWithPath: "/Volumes/SCW/Claude/Projects/HikApp/Screenshots")

    /// Each step waits, then captures the current screen in both appearances.
    struct Step {
        let name: String
        let wait: Double
    }

    static let defaultSteps: [Step] = [
        Step(name: "01-welcome", wait: 1.2),
        Step(name: "02-home", wait: 6.0),
    ]

    static func runIfRequested(steps: [Step] = defaultSteps) {
        let flag = root.appendingPathComponent("RUN")
        guard let request = try? String(contentsOf: flag, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(at: flag)
        let folderName = request.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = root.appendingPathComponent(folderName.isEmpty ? "latest" : folderName)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        Task { @MainActor in
            for step in steps {
                try? await Task.sleep(for: .seconds(step.wait))
                for style in [UIUserInterfaceStyle.dark, .light] {
                    setStyle(style)
                    try? await Task.sleep(for: .milliseconds(700))
                    capture(to: folder.appendingPathComponent("\(step.name)-\(style == .dark ? "dark" : "light").png"))
                }
                setStyle(.unspecified)
            }
            try? Data("done".utf8).write(to: folder.appendingPathComponent("DONE"))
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
#endif
