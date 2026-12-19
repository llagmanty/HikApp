#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import WatchKit

/// Saves an image of each Watch screen, for review. Simulator debug builds only.
///
/// Runs when `Screenshots/RUN_WATCH` exists in the project folder on the Mac; the file's text names the
/// output folder. Each screen is drawn with sample values, without starting a real workout.
enum WatchScreenshots {
    static let root = URL(fileURLWithPath: "/Volumes/SCW/Claude/Projects/HikApp/Screenshots")

    @MainActor
    static func runIfRequested() {
        let flag = root.appendingPathComponent("RUN_WATCH")
        guard let request = try? String(contentsOf: flag, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(at: flag)
        let name = request.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = root.appendingPathComponent(name.isEmpty ? "watch" : name)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let device = WKInterfaceDevice.current()
        let size = device.screenBounds.size

        func save<V: View>(_ view: V, manager: WorkoutManager, as file: String) {
            // Roughly the Watch's safe area: room for the clock at the top and the rounded corners.
            let content = view
                .environment(manager)
                .padding(.top, 34)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
                .frame(width: size.width, height: size.height, alignment: .top)
                .background(WatchPalette.background)
            let renderer = ImageRenderer(content: content)
            renderer.scale = device.screenScale
            if let data = renderer.uiImage?.pngData() {
                try? data.write(to: folder.appendingPathComponent(file))
            }
        }

        let start = WorkoutManager()
        save(WatchStartView(), manager: start, as: "01-start.png")

        let running = WorkoutManager()
        running.preview(phase: .running, elapsed: 1_934, distance: 2_480, heartRate: 128, calories: 214)
        save(WatchMetricsView(), manager: running, as: "02-metrics.png")
        save(WatchControlsView(), manager: running, as: "03-controls.png")

        let paused = WorkoutManager()
        paused.preview(phase: .paused, elapsed: 2_410, distance: 3_120, heartRate: 104, calories: 268)
        save(WatchMetricsView(), manager: paused, as: "04-paused.png")
        save(WatchControlsView(), manager: paused, as: "05-paused-controls.png")

        let finished = WorkoutManager()
        finished.preview(phase: .ended, elapsed: 3_725, distance: 5_530, heartRate: nil, calories: 402)
        save(WatchFinishedContent(), manager: finished, as: "06-finished.png")

        let alone = WorkoutManager()
        alone.preview(phase: .ended, elapsed: 3_725, distance: 5_530, heartRate: nil, calories: 402,
                      mirrored: false, saved: true)
        save(WatchFinishedContent(), manager: alone, as: "07-finished-alone.png")

        try? Data("done".utf8).write(to: folder.appendingPathComponent("DONE"))
    }
}
#endif
