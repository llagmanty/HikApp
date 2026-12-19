import Testing
import CoreLocation
@testable import HikApp

@Suite("Formatters")
struct FormattersTests {

    // MARK: - TimeInterval.formattedDuration

    @Test func durationUnderOneHour() {
        let value: TimeInterval = 754  // 12m 34s
        #expect(value.formattedDuration == "12:34")
    }

    @Test func durationOverOneHour() {
        let value: TimeInterval = 3661  // 1h 1m 1s
        #expect(value.formattedDuration == "1:01:01")
    }

    @Test func durationZero() {
        let value: TimeInterval = 0
        #expect(value.formattedDuration == "00:00")
    }

    // MARK: - CLLocationDistance.formattedDistance

    @Test func distanceInMeters() {
        let value: CLLocationDistance = 750
        #expect(value.formattedDistance(.metric) == "750 m")
    }

    @Test func distanceInKilometers() {
        let value: CLLocationDistance = 2345
        #expect(value.formattedDistance(.metric) == "2.35 km")
    }

    @Test func distanceExactlyOneKm() {
        let value: CLLocationDistance = 1000
        #expect(value.formattedDistance(.metric) == "1.00 km")
    }

    // MARK: - Double.formattedSpeed

    @Test func speedConversion() {
        let mps: Double = 1.0  // 1 m/s = 3.6 km/h
        #expect(mps.formattedSpeed(.metric) == "3.6 km/h")
    }

    @Test func speedZero() {
        let mps: Double = 0.0
        #expect(mps.formattedSpeed(.metric) == "0.0 km/h")
    }

    // MARK: - Units

    @Test func imperialDistanceInMiles() {
        let value: Double = 2_414.016  // 1.5 mi
        #expect(value.formattedDistance(.imperial) == "1.50 mi")
    }

    @Test func imperialShortDistanceInFeet() {
        let value: Double = 100  // 328 ft
        #expect(value.formattedDistance(.imperial) == "328 ft")
    }

    @Test func elevationInBothSystems() {
        let value: Double = 60
        #expect(value.formattedElevation(.metric) == "60 m")
        #expect(value.formattedElevation(.imperial) == "197 ft")
    }

    @Test func imperialSpeed() {
        let mps: Double = 1.0  // 2.24 mph
        #expect(mps.formattedSpeed(.imperial) == "2.2 mph")
    }

    @Test func automaticFollowsRegion() {
        #expect(UnitSystem.automatic.resolved(for: Locale(identifier: "en_US")) == .imperial)
        #expect(UnitSystem.automatic.resolved(for: Locale(identifier: "en_CA")) == .metric)
        #expect(UnitSystem.metric.resolved(for: Locale(identifier: "en_US")) == .metric)
    }

    @Test func temperatureFollowsUnits() {
        let temp = Measurement(value: 20, unit: UnitTemperature.celsius)
        #expect(temp.formatted(.metric) == "20°C")
        #expect(temp.formatted(.imperial) == "68°F")
    }

    @Test func hoursAndMinutes() {
        #expect((2_700.0).formattedHoursMinutes == "45 min")
        #expect((11_520.0).formattedHoursMinutes == "3 h 12 min")
    }

    @Test func paceInBothSystems() {
        let mps = 1_000.0 / 750  // 12:30 per km
        #expect(mps.formattedPace(.metric) == "12:30 /km")
        #expect((0.0).formattedPace(.metric) == "– /km")
        #expect((UnitSystem.metresPerMile / 1_207).formattedPace(.imperial) == "20:07 /mi")
    }
}
