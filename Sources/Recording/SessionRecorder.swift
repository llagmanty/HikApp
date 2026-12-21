import CoreLocation
import CoreMotion
import Foundation
import Observation

/// Owns everything that runs while a hike or walk is being recorded: location, steps and elevation.
///
/// Location uses `CLLocationUpdate.liveUpdates(.fitness)` with a `CLBackgroundActivitySession`,
/// so recording continues with the screen locked using only "While Using" permission.
/// The session is saved to disk every 30 seconds so a crash or a force-quit loses almost nothing.
@MainActor
@Observable
final class SessionRecorder {
    enum State: Equatable {
        case idle, recording, paused
    }

    /// Fixes less precise than this are ignored.
    static let maxHorizontalAccuracy: CLLocationAccuracy = 50
    /// A new point is kept once the user has moved this far, or after `pointInterval`.
    static let minPointSpacing: CLLocationDistance = 3
    static let pointInterval: TimeInterval = 15
    static let checkpointInterval: Duration = .seconds(30)

    private(set) var state: State = .idle
    private(set) var startDate: Date?
    private(set) var points: [TrackPoint] = []
    private(set) var currentLocation: CLLocation?
    private(set) var distance: CLLocationDistance = 0
    private(set) var steps = 0
    private(set) var elevation = ElevationTracker(threshold: ElevationTracker.barometerThreshold)
    private(set) var usesBarometer = CMAltimeter.isRelativeAltitudeAvailable()
    /// The effort of the latest stretch, for the island and the position arrow. Worked out once per
    /// new point, not on every redraw (it walks the whole route).
    private(set) var latestEffort: Effort?
    /// The elevation profile so far, for the recording panel. Also updated once per new point.
    private(set) var liveProfile: [ProfilePoint] = []
    private var pausedDuration: TimeInterval = 0
    private var pausedSince: Date?
    private var segment = 0

    private var stepsBeforeCurrentRun = 0
    private let pedometer = CMPedometer()
    private let altimeter = CMAltimeter()
    private var altimeterBase: Double?

    private var locationTask: Task<Void, Never>?
    private var checkpointTask: Task<Void, Never>?
    private var backgroundSession: CLBackgroundActivitySession?
    private var serviceSession: CLServiceSession?

    let checkpointURL: URL

    init(checkpointURL: URL = SessionCheckpointStore.defaultURL) {
        self.checkpointURL = checkpointURL
    }

    var isActive: Bool { state != .idle }

    /// Recording time without pauses.
    func activeDuration(at date: Date = .now) -> TimeInterval {
        guard let startDate else { return 0 }
        let end = pausedSince ?? date
        return max(0, end.timeIntervalSince(startDate) - pausedDuration)
    }

    var currentSpeed: CLLocationSpeed {
        guard state == .recording, let speed = currentLocation?.speed, speed > 0 else { return 0 }
        return speed
    }

    // MARK: - Lifecycle

    func start() {
        guard state == .idle else { return }
        let now = Date()
        startDate = now
        points = []
        latestEffort = nil
        liveProfile = []
        distance = 0
        steps = 0
        stepsBeforeCurrentRun = 0
        pausedDuration = 0
        pausedSince = nil
        segment = 0
        usesBarometer = CMAltimeter.isRelativeAltitudeAvailable()
        elevation = ElevationTracker(threshold: usesBarometer ? ElevationTracker.barometerThreshold : ElevationTracker.gpsThreshold)
        state = .recording

        backgroundSession = CLBackgroundActivitySession()
        serviceSession = CLServiceSession(authorization: .whenInUse)
        startLocationUpdates()
        startMotion(from: now)
        startCheckpoints()
        saveCheckpoint()
    }

    func pause() {
        guard state == .recording else { return }
        state = .paused
        pausedSince = .now
        stopMotion()
        segment += 1
        elevation.breakContinuity()
        saveCheckpoint()
    }

    func resume() {
        guard state == .paused, let since = pausedSince else { return }
        let now = Date()
        pausedDuration += now.timeIntervalSince(since)
        pausedSince = nil
        state = .recording
        startMotion(from: now)
        saveCheckpoint()
    }

    /// Stops everything and returns the finished session. The checkpoint is removed.
    func finish() -> HikingSession? {
        guard let startDate, state != .idle else { return nil }
        let end = pausedSince ?? Date()
        let session = makeSession(start: startDate, end: end, activeDuration: activeDuration(at: end))
        stopAll()
        deleteCheckpoint()
        return session
    }

    /// Ends without keeping anything.
    func discard() {
        stopAll()
        deleteCheckpoint()
    }

    private func stopAll() {
        locationTask?.cancel()
        locationTask = nil
        checkpointTask?.cancel()
        checkpointTask = nil
        stopMotion()
        backgroundSession?.invalidate()
        backgroundSession = nil
        serviceSession?.invalidate()
        serviceSession = nil
        state = .idle
        startDate = nil
        points = []
        latestEffort = nil
        liveProfile = []
        currentLocation = nil
        distance = 0
        steps = 0
        pausedSince = nil
    }

    // MARK: - Location

    private func startLocationUpdates() {
        locationTask?.cancel()
        locationTask = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    guard let self, !Task.isCancelled else { return }
                    if let location = update.location {
                        self.handle(location)
                    }
                }
            } catch {
                // Updates end when the task is cancelled; nothing else to clean up.
            }
        }
    }

    private func handle(_ location: CLLocation) {
        guard location.horizontalAccuracy >= 0,
              location.horizontalAccuracy <= Self.maxHorizontalAccuracy else { return }
        currentLocation = location
        guard state == .recording else { return }

        if let last = points.last, last.segment == segment {
            let moved = location.distance(from: last.location)
            let waited = location.timestamp.timeIntervalSince(last.timestamp)
            guard moved >= Self.minPointSpacing || waited >= Self.pointInterval else { return }
            distance += moved
        }
        points.append(TrackPoint(location, segment: segment))
        latestEffort = EffortProfile(points: points).latest
        liveProfile = RouteGeometry.profile(of: points, maxPoints: 80)

        // Without a barometer, fall back to GPS altitude when it is reasonably precise.
        if !usesBarometer, location.verticalAccuracy > 0, location.verticalAccuracy <= 20 {
            elevation.add(location.altitude)
        }
    }

    // MARK: - Steps and barometer

    private func startMotion(from date: Date) {
        if CMPedometer.isStepCountingAvailable() {
            stepsBeforeCurrentRun = steps
            pedometer.startUpdates(from: date) { @Sendable [weak self] data, error in
                guard let count = data?.numberOfSteps.intValue, error == nil else { return }
                Task { @MainActor in self?.updateSteps(count) }
            }
        }
        if usesBarometer {
            altimeterBase = nil
            altimeter.startRelativeAltitudeUpdates(to: .main) { @Sendable [weak self] data, error in
                guard let relative = data?.relativeAltitude.doubleValue, error == nil else { return }
                // Delivered on the main queue.
                MainActor.assumeIsolated { self?.updateAltitude(relative) }
            }
        }
    }

    private func stopMotion() {
        pedometer.stopUpdates()
        if usesBarometer { altimeter.stopRelativeAltitudeUpdates() }
    }

    private func updateSteps(_ countSinceRunStart: Int) {
        guard state == .recording else { return }
        steps = stepsBeforeCurrentRun + countSinceRunStart
    }

    private func updateAltitude(_ relative: Double) {
        guard state == .recording else { return }
        elevation.add(relative)
    }

    // MARK: - Checkpoints

    private func startCheckpoints() {
        checkpointTask?.cancel()
        checkpointTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.checkpointInterval)
                guard !Task.isCancelled else { return }
                self?.saveCheckpoint()
            }
        }
    }

    /// Checkpoints are written one after another on this queue, away from the main thread
    /// (a long route is a large file). Deleting goes through it too, so a late write never brings
    /// a finished session back.
    private static let checkpointQueue = DispatchQueue(label: "HikApp.checkpoint", qos: .utility)

    /// Saves the session in progress. `wait` blocks until it is written (when the app is leaving the foreground).
    func saveCheckpoint(wait: Bool = false) {
        guard let startDate, state != .idle else { return }
        let checkpoint = SessionCheckpoint(
            startDate: startDate,
            savedAt: .now,
            points: points,
            pausedDuration: pausedDuration,
            pausedSince: pausedSince,
            steps: steps,
            elevation: elevation,
            usesBarometer: usesBarometer
        )
        let url = checkpointURL
        let write: @Sendable () -> Void = { try? SessionCheckpointStore.save(checkpoint, to: url) }
        if wait {
            Self.checkpointQueue.sync(execute: write)
        } else {
            Self.checkpointQueue.async(execute: write)
        }
    }

    /// Removes the checkpoint after any write still on its way.
    private func deleteCheckpoint() {
        let url = checkpointURL
        Self.checkpointQueue.sync { SessionCheckpointStore.delete(at: url) }
    }

    // MARK: - Recovery

    /// A session left behind by a crash or force-quit, if there is one.
    func unfinishedCheckpoint() -> SessionCheckpoint? {
        guard state == .idle else { return nil }
        return SessionCheckpointStore.load(from: checkpointURL)
    }

    /// Turns a leftover checkpoint into a finished session, ending at the last save.
    func finishRecovered(_ checkpoint: SessionCheckpoint) -> HikingSession {
        let end = checkpoint.pausedSince ?? checkpoint.savedAt
        var session = HikingSession(startTime: checkpoint.startDate, endTime: end)
        session.waypoints = checkpoint.points.map(\.location)
        session.routePoints = checkpoint.points
        session.recordedDistance = TrackPoint.distance(of: checkpoint.points)
        session.recordedElevationGain = checkpoint.elevation.gain
        session.recordedElevationLoss = checkpoint.elevation.loss
        session.activeDuration = checkpoint.activeDuration
        session.steps = checkpoint.steps
        deleteCheckpoint()
        return session
    }

    #if DEBUG
    /// Used by the Simulator screenshot tour.
    func debugHandle(_ location: CLLocation) {
        handle(location)
    }

    func debugSetSteps(_ count: Int) {
        steps = count
    }

    func debugSetStartDate(_ date: Date) {
        startDate = date
    }
    #endif

    private func makeSession(start: Date, end: Date, activeDuration: TimeInterval) -> HikingSession {
        var session = HikingSession(startTime: start, endTime: end)
        session.waypoints = points.map(\.location)
        session.routePoints = points
        session.recordedDistance = distance
        session.recordedElevationGain = elevation.gain
        session.recordedElevationLoss = elevation.loss
        session.activeDuration = activeDuration
        session.steps = steps
        return session
    }
}
