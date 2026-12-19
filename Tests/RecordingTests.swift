import Testing
import CoreLocation
import Foundation
@testable import HikApp

@Suite("Elevation")
struct ElevationTrackerTests {
    @Test func countsClimbAndDescent() {
        var t = ElevationTracker(threshold: 1)
        for a in [0.0, 2, 4, 6, 3, 1] { t.add(a) }
        #expect(t.gain == 6)
        #expect(t.loss == 5)
    }

    @Test func ignoresSmallWobbles() {
        var t = ElevationTracker(threshold: 1)
        for a in [10.0, 10.4, 9.7, 10.3, 9.8, 10.2] { t.add(a) }
        #expect(t.gain == 0)
        #expect(t.loss == 0)
    }

    @Test func gpsThresholdIgnoresNoise() {
        var t = ElevationTracker(threshold: ElevationTracker.gpsThreshold)
        for a in [100.0, 103, 98, 102, 99, 110] { t.add(a) }
        #expect(t.gain == 10)
        #expect(t.loss == 0)
    }

    @Test func pauseDoesNotCountTheJump() {
        var t = ElevationTracker(threshold: 1)
        t.add(0); t.add(5)
        t.breakContinuity()
        t.add(50); t.add(52)
        #expect(t.gain == 7)
    }
}

@Suite("Route")
struct TrackPointTests {
    private func point(lat: Double, segment: Int) -> TrackPoint {
        TrackPoint(CLLocation(latitude: lat, longitude: 0), segment: segment)
    }

    @Test func distanceSkipsPausedGap() {
        // About 111 m per 0.001° of latitude.
        let points = [point(lat: 0, segment: 0), point(lat: 0.001, segment: 0),
                      point(lat: 0.010, segment: 1), point(lat: 0.011, segment: 1)]
        let d = TrackPoint.distance(of: points)
        #expect(d > 215 && d < 230)
    }

    @Test func roundTripsLocation() {
        let loc = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 43.8, longitude: -79.5),
                             altitude: 210, horizontalAccuracy: 5, verticalAccuracy: 3,
                             course: -1, speed: 1.4, timestamp: Date(timeIntervalSince1970: 1_000))
        let back = TrackPoint(loc, segment: 2).location
        #expect(back.coordinate.latitude == 43.8)
        #expect(back.altitude == 210)
        #expect(back.speed == 1.4)
        #expect(back.timestamp == loc.timestamp)
    }
}

@Suite("Checkpoint")
struct SessionCheckpointTests {
    private func makeCheckpoint() -> SessionCheckpoint {
        var elevation = ElevationTracker(threshold: 1)
        elevation.add(0); elevation.add(12)
        let start = Date(timeIntervalSince1970: 10_000)
        return SessionCheckpoint(
            startDate: start,
            savedAt: start.addingTimeInterval(3_600),
            points: [TrackPoint(CLLocation(latitude: 1, longitude: 2), segment: 0)],
            pausedDuration: 600,
            pausedSince: nil,
            steps: 4_200,
            elevation: elevation,
            usesBarometer: true
        )
    }

    @Test func savesAndLoads() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("checkpoint-\(UUID()).json")
        defer { SessionCheckpointStore.delete(at: url) }
        let checkpoint = makeCheckpoint()
        try SessionCheckpointStore.save(checkpoint, to: url)
        #expect(SessionCheckpointStore.load(from: url) == checkpoint)
        SessionCheckpointStore.delete(at: url)
        #expect(SessionCheckpointStore.load(from: url) == nil)
    }

    @Test func activeDurationLeavesOutPauses() {
        var checkpoint = makeCheckpoint()
        #expect(checkpoint.activeDuration == 3_000)
        // While paused, time stops at the start of the pause.
        checkpoint.pausedSince = checkpoint.startDate.addingTimeInterval(1_800)
        #expect(checkpoint.activeDuration == 1_200)
    }

    @Test func recoveredSessionUsesRecordedValues() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("checkpoint-\(UUID()).json")
        let recorder = SessionRecorder(checkpointURL: url)
        let session = recorder.finishRecovered(makeCheckpoint())
        #expect(session.duration == 3_000)
        #expect(session.elevationGain == 12)
        #expect(session.steps == 4_200)
        #expect(session.waypoints.count == 1)
    }
}
