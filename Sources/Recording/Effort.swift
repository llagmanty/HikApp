import CoreLocation
import Foundation

/// How hard a stretch of the route was, from its pace and how steep it was.
///
/// Climbing counts like extra distance (Naismith's rule: about 8 m of walking for every metre up), and
/// steep descents cost a little too. The result is an "equivalent flat speed", rated in four levels.
nonisolated enum Effort: Int, CaseIterable, Comparable, Sendable {
    case easy, moderate, hard, max

    var title: String {
        switch self {
        case .easy: "Easy"
        case .moderate: "Moderate"
        case .hard: "Hard"
        case .max: "Max"
        }
    }

    static func < (a: Effort, b: Effort) -> Bool { a.rawValue < b.rawValue }

    /// Speed on the flat that would take the same effort, in m/s.
    static func equivalentSpeed(speed: Double, grade: Double) -> Double {
        let extra: Double
        if grade > 0 {
            extra = 8 * grade
        } else if grade < -0.1 {
            extra = 2 * (-grade - 0.1)
        } else {
            extra = 0
        }
        return Swift.max(0, speed) * (1 + extra)
    }

    /// Easy below 1.35 m/s (an easy walk), Moderate to 1.75, Hard to 2.3, Max above.
    init(equivalentSpeed speed: Double) {
        switch speed {
        case ..<1.35: self = .easy
        case ..<1.75: self = .moderate
        case ..<2.3: self = .hard
        default: self = .max
        }
    }

    init(speed: Double, grade: Double) {
        self.init(equivalentSpeed: Effort.equivalentSpeed(speed: speed, grade: grade))
    }
}

/// A stretch of the route drawn in one effort colour.
nonisolated struct EffortRun: Equatable, Sendable {
    var effort: Effort
    var coordinates: [CLLocationCoordinate2D]

    static func == (a: EffortRun, b: EffortRun) -> Bool {
        a.effort == b.effort && a.coordinates.count == b.coordinates.count
            && zip(a.coordinates, b.coordinates).allSatisfy { $0.latitude == $1.latitude && $0.longitude == $1.longitude }
    }
}

/// A kilometre or mile marker with the effort of the stretch that ends there.
nonisolated struct EffortMarker: Sendable {
    var number: Int
    var coordinate: CLLocationCoordinate2D
    var effort: Effort
}

/// Rates a recorded route in short stretches, for the colours of the line and its markers.
nonisolated struct EffortProfile: Sendable {
    /// One rated stretch: its distance from the start, its effort and its points.
    struct Stretch: Sendable {
        var start: Double
        var end: Double
        var effort: Effort
        var coordinates: [CLLocationCoordinate2D]
    }

    /// Stretches of about this many metres are rated on their own, so GPS noise doesn't flicker.
    static let stretchLength: Double = 60

    /// Per pause segment, in order. Pause gaps are never bridged.
    private(set) var segments: [[Stretch]] = []

    init(points: [TrackPoint], stretchLength: Double = EffortProfile.stretchLength) {
        var travelled = 0.0
        var current: [TrackPoint] = []
        var lastSegment: Int?
        for point in points {
            if let lastSegment, lastSegment != point.segment {
                segments.append(Self.stretches(of: current, from: &travelled, length: stretchLength))
                current = []
            }
            current.append(point)
            lastSegment = point.segment
        }
        if !current.isEmpty {
            segments.append(Self.stretches(of: current, from: &travelled, length: stretchLength))
        }
    }

    var stretches: [Stretch] { segments.flatMap { $0 } }

    /// Neighbouring stretches with the same effort, joined into one line per colour.
    var runs: [[EffortRun]] {
        segments.map { stretches in
            var runs: [EffortRun] = []
            for stretch in stretches {
                if var last = runs.last, last.effort == stretch.effort {
                    last.coordinates.append(contentsOf: stretch.coordinates.dropFirst())
                    runs[runs.count - 1] = last
                } else {
                    runs.append(EffortRun(effort: stretch.effort, coordinates: stretch.coordinates))
                }
            }
            return runs.filter { $0.coordinates.count > 1 }
        }
    }

    /// The effort right now (the last stretch), for the current-position marker.
    var latest: Effort? { stretches.last?.effort }

    /// The effort of the first stretch, for the Start marker.
    var first: Effort? { stretches.first?.effort }

    /// The effort over a stretch of distance: the distance-weighted average of the stretches in it.
    func effort(from start: Double, to end: Double) -> Effort? {
        var weighted = 0.0
        var total = 0.0
        for stretch in stretches {
            let overlap = min(end, stretch.end) - max(start, stretch.start)
            guard overlap > 0 else { continue }
            weighted += Double(stretch.effort.rawValue) * overlap
            total += overlap
        }
        guard total > 0 else { return nil }
        return Effort(rawValue: Int((weighted / total).rounded())) ?? .easy
    }

    var totalDistance: Double { stretches.last?.end ?? 0 }

    /// Markers every `interval` metres, each with the effort of the stretch it closes.
    func markers(every interval: Double) -> [EffortMarker] {
        let lines = segments.map { $0.flatMap(\.coordinates) }
        return RouteGeometry.markers(along: lines, every: interval).map { marker in
            let end = Double(marker.number) * interval
            let effort = effort(from: end - interval, to: end) ?? .easy
            return EffortMarker(number: marker.number, coordinate: marker.coordinate, effort: effort)
        }
    }

    /// The effort of the last `interval` metres, for the Finish marker.
    func finishEffort(over interval: Double) -> Effort? {
        let end = totalDistance
        return effort(from: max(0, end - interval), to: end)
    }

    // MARK: - Rating

    private static func stretches(of points: [TrackPoint], from travelled: inout Double, length: Double) -> [Stretch] {
        guard points.count > 1 else { return [] }
        let altitudes = smoothedAltitudes(points)
        var result: [Stretch] = []
        var startIndex = 0
        var distance = 0.0
        for index in 1..<points.count {
            distance += points[index].location.distance(from: points[index - 1].location)
            let isLast = index == points.count - 1
            guard distance >= length || isLast else { continue }
            let coordinates = points[startIndex...index].map {
                CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            }
            let effort: Effort
            if distance < length / 4, let previous = result.last {
                // A short tail takes the effort of the stretch before it.
                effort = previous.effort
            } else {
                let seconds = points[index].timestamp.timeIntervalSince(points[startIndex].timestamp)
                let reported = points[startIndex...index].map(\.speed).filter { $0 > 0 }
                let speed = seconds > 0
                    ? distance / seconds
                    : (reported.isEmpty ? 0 : reported.reduce(0, +) / Double(reported.count))
                let grade = distance > 0 ? (altitudes[index] - altitudes[startIndex]) / distance : 0
                effort = Effort(speed: speed, grade: grade)
            }
            result.append(Stretch(start: travelled, end: travelled + distance, effort: effort, coordinates: coordinates))
            travelled += distance
            startIndex = index
            distance = 0
        }
        return smoothed(result)
    }

    /// Averages each altitude with its neighbours, so GPS noise doesn't read as climbing. The window
    /// stays centred (it narrows towards the ends), so a steady climb isn't flattened at the last point.
    private static func smoothedAltitudes(_ points: [TrackPoint]) -> [Double] {
        points.indices.map { index in
            let width = min(2, index, points.count - 1 - index)
            let range = (index - width)...(index + width)
            return points[range].map(\.altitude).reduce(0, +) / Double(range.count)
        }
    }

    /// A single stretch that differs from two matching neighbours takes their effort.
    private static func smoothed(_ stretches: [Stretch]) -> [Stretch] {
        guard stretches.count > 2 else { return stretches }
        var result = stretches
        for index in 1..<(stretches.count - 1) {
            let before = stretches[index - 1].effort, after = stretches[index + 1].effort
            if before == after, stretches[index].effort != before {
                result[index].effort = before
            }
        }
        return result
    }
}
