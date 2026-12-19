import Foundation

/// Adds up climb and descent from a stream of altitude readings.
///
/// Small wobbles are ignored: a change only counts once the altitude has moved `threshold` metres
/// away from the last counted level. The barometer is steady, so it uses a small threshold;
/// GPS altitude is noisy, so it uses a larger one.
nonisolated struct ElevationTracker: Codable, Equatable, Sendable {
    static let barometerThreshold = 1.0
    static let gpsThreshold = 4.0

    var threshold: Double
    private(set) var gain: Double = 0
    private(set) var loss: Double = 0
    private var reference: Double?

    init(threshold: Double) {
        self.threshold = threshold
    }

    mutating func add(_ altitude: Double) {
        guard let ref = reference else {
            reference = altitude
            return
        }
        let change = altitude - ref
        if change >= threshold {
            gain += change
            reference = altitude
        } else if change <= -threshold {
            loss += -change
            reference = altitude
        }
    }

    /// Forget the last level, for example after a pause, without losing the totals.
    mutating func breakContinuity() {
        reference = nil
    }
}
