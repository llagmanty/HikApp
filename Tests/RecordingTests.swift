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

@Suite("Route geometry")
struct RouteGeometryTests {
    private func point(_ lon: Double, alt: Double, segment: Int = 0) -> TrackPoint {
        TrackPoint(CLLocation(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: lon), altitude: alt,
                              horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: Date()), segment: segment)
    }

    @Test func profileFollowsDistance() {
        // 0.001° of longitude at the equator is about 111 m.
        let points = (0..<5).map { point(Double($0) * 0.001, alt: 100) }
        let profile = RouteGeometry.profile(of: points)
        #expect(profile.count == 5)
        #expect(profile.first?.distance == 0)
        #expect(abs((profile.last?.distance ?? 0) - 445) < 2)
        #expect(profile.allSatisfy { $0.altitude == 100 })
    }

    @Test func profileIsThinned() {
        let points = (0..<500).map { point(Double($0) * 0.0001, alt: Double($0)) }
        #expect(RouteGeometry.profile(of: points, maxPoints: 100).count == 100)
    }

    @Test func markersAtEachInterval() {
        // About 2.2 km in a straight line: markers at 1 and 2 km.
        let line = (0...20).map { CLLocationCoordinate2D(latitude: 0, longitude: Double($0) * 0.001) }
        let markers = RouteGeometry.markers(along: [line], every: 1_000)
        #expect(markers.map(\.number) == [1, 2])
        #expect(abs(markers[0].coordinate.longitude - 0.00898) < 0.0001)
    }

    @Test func markersSkipPauseGaps() {
        let first = (0...5).map { CLLocationCoordinate2D(latitude: 0, longitude: Double($0) * 0.001) }
        let second = (0...5).map { CLLocationCoordinate2D(latitude: 0, longitude: 1 + Double($0) * 0.001) }
        // Two 556 m pieces, far apart: one marker, not one for the jump between them.
        #expect(RouteGeometry.markers(along: [first, second], every: 1_000).map(\.number) == [1])
    }
}

@Suite("Effort")
struct EffortTests {
    /// A straight line north, one point every `spacing` metres and `seconds` apart, climbing `climb` metres per point.
    private func line(count: Int, spacing: Double = 10, seconds: Double = 8, climb: Double = 0,
                      from start: (lat: Double, alt: Double, time: Double) = (43.6, 100, 0), segment: Int = 0) -> [TrackPoint] {
        (0..<count).map { i in
            let location = CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: start.lat + Double(i) * spacing / 111_195, longitude: -79.4),
                altitude: start.alt + Double(i) * climb,
                horizontalAccuracy: 5, verticalAccuracy: 3, course: -1, speed: spacing / seconds,
                timestamp: Date(timeIntervalSince1970: start.time + Double(i) * seconds))
            return TrackPoint(location, segment: segment)
        }
    }

    @Test func climbingCountsAsExtraEffort() {
        #expect(Effort(speed: 1.2, grade: 0) == .easy)
        #expect(Effort(speed: 1.5, grade: 0) == .moderate)
        #expect(Effort(speed: 1.2, grade: 0.08) == .hard)   // 1.2 × 1.64 ≈ 1.97
        #expect(Effort(speed: 1.0, grade: 0.2) == .max)     // 1.0 × 2.6
        #expect(Effort(speed: 1.2, grade: -0.05) == .easy)  // gentle descents are free
        #expect(Effort.equivalentSpeed(speed: 1, grade: -0.3) > 1)
    }

    @Test func flatThenSteepGivesTwoRuns() {
        let flat = line(count: 31, spacing: 10, seconds: 8)               // 1.25 m/s on the flat
        let end = flat.last!
        let steep = line(count: 31, spacing: 10, seconds: 10, climb: 2,    // 1 m/s at 20 %
                         from: (end.latitude, end.altitude, end.timestamp.timeIntervalSince1970))
        let profile = EffortProfile(points: flat + steep.dropFirst())
        let runs = profile.runs.joined().map(\.effort)
        #expect(runs.first == .easy)
        #expect(runs.last == .max)
        #expect(profile.latest == .max)
        #expect(profile.first == .easy)
    }

    @Test func pausesStartANewLine() {
        let before = line(count: 20)
        let after = line(count: 20, from: (43.61, 100, 1_000), segment: 1)
        let profile = EffortProfile(points: before + after)
        #expect(profile.segments.count == 2)
        #expect(profile.runs.count == 2)
    }

    @Test func markersTakeTheEffortOfTheirKilometre() {
        let easy = line(count: 101, spacing: 10, seconds: 8)              // 1 km easy
        let end = easy.last!
        let hard = line(count: 102, spacing: 10, seconds: 10, climb: 1,    // just over 1 km at 10 %, 1 m/s
                        from: (end.latitude, end.altitude, end.timestamp.timeIntervalSince1970))
        let profile = EffortProfile(points: easy + hard.dropFirst())
        let markers = profile.markers(every: 1_000)
        #expect(markers.map(\.number) == [1, 2])
        #expect(markers.first?.effort == .easy)
        #expect(markers.last?.effort == .hard)
        #expect(profile.finishEffort(over: 1_000) == .hard)
    }

    @Test func tooFewPointsDrawNothing() {
        #expect(EffortProfile(points: []).runs.isEmpty)
        #expect(EffortProfile(points: line(count: 1)).latest == nil)
    }
}

@Suite("Bearing")
struct BearingTests {
    @Test func compassDirections() {
        let here = CLLocationCoordinate2D(latitude: 43.6, longitude: -79.4)
        let north = CLLocationCoordinate2D(latitude: 43.61, longitude: -79.4)
        let east = CLLocationCoordinate2D(latitude: 43.6, longitude: -79.39)
        let south = CLLocationCoordinate2D(latitude: 43.59, longitude: -79.4)
        let west = CLLocationCoordinate2D(latitude: 43.6, longitude: -79.41)
        #expect(abs(RouteGeometry.bearing(from: here, to: north) - 0) < 0.5)
        #expect(abs(RouteGeometry.bearing(from: here, to: east) - 90) < 0.5)
        #expect(abs(RouteGeometry.bearing(from: here, to: south) - 180) < 0.5)
        #expect(abs(RouteGeometry.bearing(from: here, to: west) - 270) < 0.5)
    }
}

@Suite("Recorder")
@MainActor
struct SessionRecorderTests {
    @Test func checkpointIsWrittenAndRemovedInOrder() throws {
        let url = URL.temporaryDirectory.appendingPathComponent("recorder-\(UUID().uuidString).json")
        let recorder = SessionRecorder(checkpointURL: url)
        recorder.start()
        recorder.saveCheckpoint()
        recorder.saveCheckpoint(wait: true)
        #expect(SessionCheckpointStore.load(from: url) != nil)
        recorder.discard()
        // A write still queued must not bring the checkpoint back after it was deleted.
        #expect(SessionCheckpointStore.load(from: url) == nil)
        #expect(recorder.liveProfile.isEmpty && recorder.latestEffort == nil)
    }
}
