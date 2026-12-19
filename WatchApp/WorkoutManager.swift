import CoreLocation
import Foundation
import HealthKit
import Observation

/// Runs a hike or walk on the Watch: the workout session for heart rate and calories, mirrored to
/// the iPhone, which records the GPS route and saves the workout from its summary.
///
/// If the iPhone can't be reached when the session starts, the Watch works alone: it records the
/// route itself and saves the workout to Health when the session ends.
@MainActor
@Observable
final class WorkoutManager: NSObject {
    static let shared = WorkoutManager()

    enum Phase: Equatable {
        case idle, starting, running, paused, ended
    }

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var routeBuilder: HKWorkoutRouteBuilder?
    private var locationTask: Task<Void, Never>?

    private(set) var phase: Phase = .idle
    private(set) var startDate: Date?
    private(set) var endDate: Date?
    private(set) var heartRate: Double?
    private(set) var activeCalories: Double = 0
    private(set) var watchDistance: Double = 0
    /// The iPhone's distance from its GPS route, when the session is shared with it.
    private(set) var phoneDistance: Double?
    private(set) var units: UnitSystem = .automatic
    /// True once the session is shared with the iPhone. The iPhone then saves the workout.
    private(set) var isMirrored = false
    private(set) var savedToHealth = false
    private(set) var problem: String?
    /// Fixed values for screenshots of each screen.
    private var previewElapsed: TimeInterval?

    var distance: Double { phoneDistance ?? watchDistance }

    /// Time without pauses.
    func elapsed(at date: Date) -> TimeInterval {
        if let previewElapsed { return previewElapsed }
        return builder?.elapsedTime(at: date) ?? 0
    }

    static let shareTypes: Set<HKSampleType> = [HKObjectType.workoutType(), HKSeriesType.workoutRoute()]
    static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKQuantityType(.distanceWalkingRunning),
    ]

    static var hikingConfiguration: HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .hiking
        configuration.locationType = .outdoor
        return configuration
    }

    // MARK: - Controls

    /// Starts a session, from the Start button or when the iPhone opens the app with a workout.
    func start(configuration: HKWorkoutConfiguration? = nil) async {
        guard phase == .idle || phase == .ended else { return }
        let configuration = configuration ?? Self.hikingConfiguration
        reset()
        phase = .starting
        do {
            try await store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes)
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder

            let start = Date()
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
            startDate = start
            phase = .running
            do {
                try await session.startMirroringToCompanionDevice()
                isMirrored = true
            } catch {
                // No iPhone nearby: record the route here.
                recordRoute()
            }
        } catch {
            problem = "HikApp couldn't start a workout. Check Health permissions on your iPhone."
            phase = .idle
            session = nil
            builder = nil
        }
    }

    func pause() {
        session?.pause()
    }

    func resume() {
        session?.resume()
    }

    func end() {
        session?.stopActivity(with: .now)
    }

    /// Back to the Start screen.
    func reset() {
        locationTask?.cancel()
        locationTask = nil
        session = nil
        builder = nil
        routeBuilder = nil
        startDate = nil
        endDate = nil
        heartRate = nil
        activeCalories = 0
        watchDistance = 0
        phoneDistance = nil
        isMirrored = false
        savedToHealth = false
        problem = nil
        previewElapsed = nil
        phase = .idle
    }

    // MARK: - Session events

    private func sessionChanged(to state: HKWorkoutSessionState, at date: Date) {
        switch state {
        case .running: phase = .running
        case .paused: phase = .paused
        case .stopped:
            // Stopped here or from the iPhone: end, then finish.
            session?.end()
        case .ended:
            Task { await finish(at: date) }
        default: break
        }
    }

    /// Only one device saves the workout: the iPhone when the session was shared, otherwise the Watch.
    private func finish(at date: Date) async {
        guard phase != .ended else { return }
        locationTask?.cancel()
        endDate = date
        if let builder {
            do {
                try await builder.endCollection(at: date)
                if isMirrored {
                    builder.discardWorkout()
                } else if let workout = try await builder.finishWorkout() {
                    savedToHealth = true
                    if let routeBuilder {
                        _ = try? await routeBuilder.finishRoute(with: workout, metadata: nil)
                    }
                }
            } catch {
                problem = "The workout couldn't be saved."
            }
        }
        phase = .ended
    }

    private func update(_ reading: LiveReading) {
        if let bpm = reading.heartRate { heartRate = bpm }
        if let kcal = reading.activeCalories { activeCalories = kcal }
        if let metres = reading.distance { watchDistance = metres }
    }

    private func received(_ message: WorkoutLinkMessage) {
        if let distance = message.distance { phoneDistance = distance }
        if let raw = message.units, let system = UnitSystem(rawValue: raw) { units = system }
    }

    /// The Watch's own route, when it works without the iPhone.
    private func recordRoute() {
        let routeBuilder = HKWorkoutRouteBuilder(healthStore: store, device: nil)
        self.routeBuilder = routeBuilder
        locationTask = Task {
            let authorization = CLServiceSession(authorization: .whenInUse)
            defer { authorization.invalidate() }
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    if Task.isCancelled { break }
                    guard phase == .running, let location = update.location,
                          location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 50 else { continue }
                    try? await routeBuilder.insertRouteData([location])
                }
            } catch {}
        }
    }

    // MARK: - Screenshots

    #if DEBUG
    /// Puts the manager in a state for a screenshot, without starting a real workout.
    func preview(phase: Phase, elapsed: TimeInterval, distance: Double, heartRate: Double?, calories: Double,
                 mirrored: Bool = true, saved: Bool = false) {
        self.phase = phase
        previewElapsed = elapsed
        startDate = Date().addingTimeInterval(-elapsed)
        endDate = phase == .ended ? Date() : nil
        watchDistance = distance
        phoneDistance = nil
        self.heartRate = heartRate
        activeCalories = calories
        isMirrored = mirrored
        savedToHealth = saved
    }
    #endif
}

extension WorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        Task { @MainActor in self.sessionChanged(to: toState, at: date) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        Task { @MainActor in self.problem = "The workout stopped unexpectedly." }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let messages = data.compactMap(WorkoutLinkMessage.decoded(from:))
        Task { @MainActor in messages.forEach(self.received) }
    }
}

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let reading = LiveReading(builder: workoutBuilder)
        Task { @MainActor in self.update(reading) }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
