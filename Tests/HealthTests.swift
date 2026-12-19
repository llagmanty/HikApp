import Testing
import CoreLocation
import Foundation
import HealthKit
@testable import HikApp

@Suite("Apple Health workout")
struct WorkoutPlanTests {
    private func makeSummary() -> HikingSession {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var s = HikingSession(startTime: start, endTime: start.addingTimeInterval(4_000))
        // Stored out of order on purpose: the route must be written in time order.
        s.routePoints = (0..<1_203).reversed().map { i in
            TrackPoint(CLLocation(coordinate: CLLocationCoordinate2D(latitude: 43 + Double(i) * 0.0001, longitude: -79),
                                  altitude: 100, horizontalAccuracy: 5, verticalAccuracy: 5, course: -1, speed: 1.2,
                                  timestamp: start.addingTimeInterval(Double(i) * 3)),
                       segment: 0)
        }
        s.recordedDistance = 5_400
        s.recordedElevationGain = 210
        s.activeDuration = 3_600
        return s
    }

    @Test func tagSetsWorkoutType() {
        #expect(WorkoutPlan(summary: makeSummary(), kind: .hike).activityType == .hiking)
        #expect(WorkoutPlan(summary: makeSummary(), kind: .walk).activityType == .walking)
    }

    @Test func usesRecordedValues() {
        let plan = WorkoutPlan(summary: makeSummary(), kind: .hike)
        #expect(plan.distance == 5_400)
        #expect(plan.elevationAscended == 210)
        #expect(plan.end.timeIntervalSince(plan.start) == 4_000)
        #expect(plan.activeEnergy == nil)
        let climb = plan.metadata[HKMetadataKeyElevationAscended] as? HKQuantity
        #expect(climb?.doubleValue(for: .meter()) == 210)
    }

    @Test func includesCaloriesWhenMeasured() {
        var summary = makeSummary()
        summary.activeCalories = 320
        #expect(WorkoutPlan(summary: summary, kind: .hike).activeEnergy == 320)
    }

    @Test func routeIsInTimeOrderAndBatched() {
        let plan = WorkoutPlan(summary: makeSummary(), kind: .hike)
        #expect(plan.route.count == 1_203)
        #expect(zip(plan.route, plan.route.dropFirst()).allSatisfy { $0.timestamp < $1.timestamp })
        let batches = plan.routeBatches()
        #expect(batches.map(\.count) == [500, 500, 203])
    }
}

@Suite("Watch link")
struct WatchLinkTests {
    @Test func messageRoundTrips() throws {
        let message = WorkoutLinkMessage(distance: 1_234.5, units: UnitSystem.imperial.rawValue)
        let decoded = try #require(WorkoutLinkMessage.decoded(from: message.encoded()))
        #expect(decoded == message)
        #expect(WorkoutLinkMessage.decoded(from: Data("nonsense".utf8)) == nil)
    }

    @Test func sessionStatesMapToRecording() {
        #expect(WorkoutLinkEvent(.running) == .running)
        #expect(WorkoutLinkEvent(.paused) == .paused)
        #expect(WorkoutLinkEvent(.stopped) == .ended)
        #expect(WorkoutLinkEvent(.ended) == .ended)
        #expect(WorkoutLinkEvent(.prepared) == nil)
        #expect(WorkoutLinkEvent(.notStarted) == nil)
    }

    @Test func eventsWithoutASessionChangeNothing() {
        let recorder = SessionRecorder(checkpointURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("watchlink-\(UUID().uuidString).json"))
        let link = WatchLink(recorder: recorder)
        link.apply(.paused)
        link.apply(.running)
        link.apply(.ended)
        #expect(recorder.state == .idle)
        #expect(link.endRequested == false)
        #expect(link.isConnected == false)
        // Nothing to send to without a Watch.
        link.share(distance: 500, units: .metric)
    }
}
