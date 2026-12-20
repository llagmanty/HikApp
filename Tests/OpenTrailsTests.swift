import Testing
import CoreLocation
import Foundation
@testable import HikApp

@Suite("Open trail data")
struct OpenTrailsTests {
    private func makeTrail() -> SavedTrail {
        SavedTrail(source: .ontario, name: "Schomberg Side Trail", length: 4_200,
                   manager: "Oak Ridges Trail Association", uses: "Hiking or Walking",
                   website: URL(string: "https://www.oakridgestrail.org"), savedAt: Date(timeIntervalSince1970: 1_800_000_000),
                   lines: [[[44.0, -79.7], [44.01, -79.71]], [[44.02, -79.72], [44.03, -79.73], [44.04, -79.74]]])
    }

    @Test func savedTrailKeepsItsRouteThroughEncoding() throws {
        let trail = makeTrail()
        let decoded = try JSONDecoder().decode(SavedTrail.self, from: JSONEncoder().encode(trail))
        #expect(decoded == trail)
        #expect(decoded.coordinateLines.map(\.count) == [2, 3])
        #expect(decoded.start?.latitude == 44.0)
        #expect(decoded.start?.longitude == -79.7)
    }

    @Test func idsSeparateSources() {
        let ontario = makeTrail()
        let parks = SavedTrail(source: .parksCanada, name: ontario.name, length: nil, manager: nil, uses: nil,
                               website: nil, savedAt: .now, lines: ontario.lines)
        #expect(ontario.id != parks.id)
    }

    @Test func everySourceHasACredit() {
        for source in TrailSource.allCases {
            #expect(source.credit.contains("Open Government Licence"))
            #expect(source.queryURL.scheme == "https")
        }
    }
}

@Suite("Trail effort colours")
struct TrailEffortTests {
    /// A straight line north from 44°N, one point every ~11 m, with the given elevation per point.
    private func line(_ elevations: [Double]?) -> [[[Double]]] {
        let count = elevations?.count ?? 40
        return [(0..<count).map { i in
            let lat = 44.0 + Double(i) * 0.0001
            if let elevations { return [lat, -79.6, elevations[i]] }
            return [lat, -79.6]
        }]
    }

    @Test func noElevationNoRatingIsUnknown() {
        let runs = TrailEffort.runs(lines: line(nil), rating: nil)
        #expect(runs.count == 1)
        #expect(runs[0].effort == nil)
        #expect(TrailEffort.basis(lines: line(nil), rating: nil) == .none)
    }

    @Test func ratingColoursTheWholeTrail() {
        let runs = TrailEffort.runs(lines: line(nil), rating: .moderate)
        #expect(runs.map(\.effort) == [.moderate])
        #expect(TrailEffort.basis(lines: line(nil), rating: .difficult) == .rating(.difficult))
    }

    @Test func flatElevationIsNotRealElevation() {
        #expect(!TrailEffort.hasElevation(line(Array(repeating: 0, count: 40))))
    }

    @Test func steepClimbIsHarderThanFlat() {
        // 20 points flat, then 20 points climbing 2 m per ~11 m (about 18%).
        let z = (0..<40).map { $0 < 20 ? 200.0 : 200 + Double($0 - 19) * 2 }
        let runs = TrailEffort.runs(lines: line(z), rating: nil)
        #expect(TrailEffort.basis(lines: line(z), rating: nil) == .elevation)
        #expect(runs.first?.effort == .easy)
        #expect((runs.last?.effort ?? .easy) >= .hard)
    }

    @Test func ratingParsesBothLanguages() {
        #expect(TrailRating(text: "Easy / Facile") == .easy)
        #expect(TrailRating(text: "Modéré") == .moderate)
        #expect(TrailRating(text: "Difficult/Difficile") == .difficult)
        #expect(TrailRating(text: nil) == nil)
    }
}
