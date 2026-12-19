import Foundation
import HealthKit
import Observation

/// The iPhone's side of a workout shared with the Apple Watch.
///
/// The Watch runs the workout session (for the heart rate) and mirrors it here. The iPhone records the
/// GPS route as usual and is the only device that saves the workout, from the summary, with the Hike
/// or Walk tag chosen there; the Watch discards its copy. Pause, resume and end work from either device.
/// Without a Watch, nothing here is used and the iPhone works on its own.
@MainActor
@Observable
final class WatchLink: NSObject {
    private let store = HKHealthStore()
    private let recorder: SessionRecorder
    private var session: HKWorkoutSession?

    private(set) var isConnected = false
    private(set) var heartRate: Double?
    private(set) var activeCalories: Double?
    /// Changes each time a session is started on the Watch; Home opens the recording screen.
    private(set) var startCount = 0
    /// Set when the Watch ended the session. The recording screen finishes it and clears this.
    var endRequested = false

    private var lastSentDistance: Double = -1_000
    private var lastSentAt: Date = .distantPast

    init(recorder: SessionRecorder) {
        self.recorder = recorder
        super.init()
        guard HKHealthStore.isHealthDataAvailable() else { return }
        // Set at launch: the system may start HikApp in the background to hand over the session.
        store.workoutSessionMirroringStartHandler = { [weak self] session in
            let handoff = MainActorHandoff(value: session)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.attach(handoff.value) }
            }
        }
    }

    // MARK: - From the iPhone

    /// Opens HikApp on the Watch and starts its workout there, which then mirrors back to this iPhone.
    /// Does nothing (and needs nothing) when there is no Watch with HikApp.
    func startWatchApp() {
        guard HKHealthStore.isHealthDataAvailable(), session == nil else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .hiking
        configuration.locationType = .outdoor
        store.startWatchApp(with: configuration) { _, _ in }
    }

    func pause() {
        session?.pause()
    }

    func resume() {
        session?.resume()
    }

    /// Ends the Watch's session when the user finishes on the iPhone.
    func end() {
        session?.stopActivity(with: .now)
        detach()
    }

    /// Sends the iPhone's distance (and units) to the Watch, at most every 10 m or 15 seconds.
    func share(distance: Double, units: UnitSystem, now: Date = .now) {
        guard let session, isConnected else { return }
        guard abs(distance - lastSentDistance) >= 10 || now.timeIntervalSince(lastSentAt) >= 15 else { return }
        lastSentDistance = distance
        lastSentAt = now
        guard let data = try? WorkoutLinkMessage(distance: distance, units: units.rawValue).encoded() else { return }
        session.sendToRemoteWorkoutSession(data: data) { _, _ in }
    }

    // MARK: - From the Watch

    private func attach(_ session: HKWorkoutSession) {
        self.session = session
        session.delegate = self
        session.associatedWorkoutBuilder().delegate = self
        isConnected = true
        heartRate = nil
        activeCalories = nil
        lastSentAt = .distantPast
        if recorder.state == .idle {
            recorder.start()
            startCount += 1
        }
        if let event = WorkoutLinkEvent(session.state) { apply(event) }
    }

    func apply(_ event: WorkoutLinkEvent) {
        switch event {
        case .running: recorder.resume()
        case .paused: recorder.pause()
        case .ended:
            if recorder.isActive { endRequested = true }
            detach()
        }
    }

    private func detach() {
        session = nil
        isConnected = false
        heartRate = nil
        activeCalories = nil
    }

    private func update(_ reading: LiveReading) {
        if let bpm = reading.heartRate { heartRate = bpm }
        if let kcal = reading.activeCalories { activeCalories = kcal }
    }
}

extension WatchLink: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        guard let event = WorkoutLinkEvent(toState) else { return }
        Task { @MainActor in self.apply(event) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: (any Error)?) {
        // The iPhone keeps recording on its own; the heart rate falls back to Health.
        Task { @MainActor in
            self.isConnected = false
            self.heartRate = nil
        }
    }
}

extension WatchLink: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let reading = LiveReading(builder: workoutBuilder)
        Task { @MainActor in self.update(reading) }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
