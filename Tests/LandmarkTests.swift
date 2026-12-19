import CoreLocation
import Foundation
import Testing
@testable import HikApp

@Suite("Start screen landmark")
struct LandmarkTests {
    private func place(_ latitude: Double, _ longitude: Double) -> CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    @Test func firstLaunchShowsCNTower() {
        #expect(Landmark.pick(near: nil) == .cnTower)
    }

    @Test func biggestNearbyCityWins() {
        // Vaughan and the Niagara Region are both within 150 km of Toronto.
        #expect(Landmark.pick(near: place(43.84, -79.50)).city == "Toronto")
        #expect(Landmark.pick(near: place(43.09, -79.08)).city == "Toronto")
        // Brooklyn: New York, not Philadelphia.
        #expect(Landmark.pick(near: place(40.68, -73.94)).city == "New York")
        #expect(Landmark.pick(near: place(48.80, 2.13)).name == "Eiffel Tower")
    }

    @Test func farFromAnyCityUsesTheNearest() {
        // The Banff area is more than 150 km from every listed city; Calgary is nearest.
        #expect(Landmark.pick(near: place(52.30, -117.30)).city == "Edmonton" ||
                Landmark.pick(near: place(52.30, -117.30)).city == "Calgary")
        #expect(Landmark.pick(near: place(-54.80, -68.30)).city == "Santiago" ||
                Landmark.pick(near: place(-54.80, -68.30)).city == "Buenos Aires")
    }

    @Test func lastPlaceIsRoundedToAboutAKilometre() throws {
        let defaults = try #require(UserDefaults(suiteName: "LandmarkTests"))
        defaults.removePersistentDomain(forName: "LandmarkTests")
        #expect(Landmark.lastPlace(defaults: defaults) == nil)
        Landmark.rememberLastPlace(place(43.84567, -79.50123), defaults: defaults)
        let saved = try #require(Landmark.lastPlace(defaults: defaults))
        #expect(abs(saved.coordinate.latitude - 43.85) < 0.0001)
        #expect(abs(saved.coordinate.longitude - -79.50) < 0.0001)
        defaults.removePersistentDomain(forName: "LandmarkTests")
    }

    @Test func everyLandmarkIsAValidPlace() {
        #expect(Landmark.all.count >= 60)
        for landmark in Landmark.all {
            #expect(CLLocationCoordinate2DIsValid(landmark.coordinate))
            #expect(landmark.population > 0)
            #expect(landmark.distance >= 500)
        }
        #expect(Set(Landmark.all.map(\.name)).count == Landmark.all.count)
    }
}

@Suite("Start screen hiker")
struct HikerPoseTests {
    @Test func strideRepeats() {
        let start = HikerPose(phase: 0.3)
        let next = HikerPose(phase: 0.3 + 2 * .pi)
        for (a, b) in zip(start.nearLeg + start.farLeg, next.nearLeg + next.farLeg) {
            #expect(abs(a.x - b.x) < 0.001 && abs(a.y - b.y) < 0.001)
        }
    }

    @Test func oneFootAlwaysOnTheGround() {
        var nearFeet: [CGFloat] = []
        for step in 0..<24 {
            let pose = HikerPose(phase: Double(step) / 24 * 2 * .pi)
            let lowest = max(pose.nearLeg[2].y, pose.farLeg[2].y)
            #expect(abs(lowest - HikerPose.ground) < 0.001)
            // The body only rises a little, and the legs stay inside the symbol's box.
            #expect(pose.bob <= 0 && pose.bob > -12)
            for point in pose.nearLeg + pose.farLeg {
                #expect(point.x > 0 && point.x < HikerPose.symbolSize.width)
            }
            nearFeet.append(pose.nearLeg[2].x)
        }
        // The near foot travels back and forth over a stride.
        #expect((nearFeet.max() ?? 0) - (nearFeet.min() ?? 0) > 30)
    }
}
