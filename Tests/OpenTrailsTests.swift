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
