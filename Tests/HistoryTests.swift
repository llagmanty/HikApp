import Testing
import CoreLocation
import Foundation
import SwiftData
@testable import HikApp

@Suite("History")
struct HistoryTests {
    private func makeSummary(start: Date = Date(timeIntervalSince1970: 1_700_000_000)) -> HikingSession {
        var s = HikingSession(startTime: start, endTime: start.addingTimeInterval(3_900))
        let points = [
            TrackPoint(CLLocation(latitude: 43.0, longitude: -79.0), segment: 0),
            TrackPoint(CLLocation(latitude: 43.001, longitude: -79.0), segment: 0),
            TrackPoint(CLLocation(latitude: 43.01, longitude: -79.0), segment: 1),
        ]
        s.routePoints = points
        s.waypoints = points.map(\.location)
        s.recordedDistance = 2_500
        s.recordedElevationGain = 120
        s.recordedElevationLoss = 110
        s.activeDuration = 3_600
        s.steps = 3_300
        s.heartRateSamples = [(date: start, bpm: 100), (date: start, bpm: 140)]
        s.activeCalories = 250
        return s
    }

    @Test func savesAndReadsBack() throws {
        let container = try HistoryStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        context.insert(Session(summary: makeSummary(), kind: .walk))
        try context.save()

        let saved = try #require(try context.fetch(FetchDescriptor<Session>()).first)
        #expect(saved.kind == .walk)
        #expect(saved.distance == 2_500)
        #expect(saved.movingTime == 3_600)
        #expect(saved.duration == 3_900)
        #expect(saved.elevationGain == 120)
        #expect(saved.steps == 3_300)
        #expect(saved.averageHeartRate == 120)
        #expect(saved.maxHeartRate == 140)
        #expect(saved.activeCalories == 250)
        #expect(saved.route.count == 3)
        #expect(saved.route.last?.segment == 1)
    }

    @Test func detailUsesSavedValues() throws {
        let session = Session(summary: makeSummary(), kind: .hike)
        let summary = session.summary
        #expect(summary.totalDistance == 2_500)
        #expect(summary.duration == 3_600)
        #expect(summary.averageHeartRate == 120)
        #expect(summary.routeSegments.count == 2)
    }

    @Test func tagCanChange() {
        let session = Session(summary: makeSummary(), kind: .hike)
        session.kind = .walk
        #expect(session.kindRaw == "walk")
    }

    @Test func groupsByMonthNewestFirst() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
            calendar.date(from: DateComponents(year: y, month: m, day: d))!
        }
        let sessions = [date(2026, 11, 3), date(2026, 12, 18), date(2026, 12, 2), date(2026, 11, 28)]
            .map { Session(summary: makeSummary(start: $0), kind: .hike) }
        let groups = Session.groupedByMonth(sessions, calendar: calendar)
        #expect(groups.count == 2)
        #expect(groups[0].month == date(2026, 12, 1))
        #expect(groups[0].sessions.map(\.startDate) == [date(2026, 12, 18), date(2026, 12, 2)])
        #expect(groups[1].sessions.count == 2)
    }

    @Test func deleteOneAndAll() throws {
        let container = try HistoryStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let sessions = (0..<3).map { _ in Session(summary: makeSummary(), kind: .hike) }
        sessions.forEach(context.insert)
        try context.save()

        context.delete(sessions[0])
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Session>()) == 2)

        try context.delete(model: Session.self)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Session>()) == 0)
    }
}
