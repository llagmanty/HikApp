import CoreLocation
import Foundation

/// Open government trail data (Miguel's option 2, Dec 20 2026): what's available is looked up only
/// when the Trails nearby list opens, and a trail's route is downloaded only when you choose to
/// download it. Downloaded trails are kept on this iPhone for later, with no network needed.
///
/// Sources, both open government data:
/// - Ontario Trail Network (Ontario's Land Information Ontario service), Open Government Licence – Ontario.
/// - Parks Canada trails (Parks Canada's map service), Open Government Licence – Canada.
nonisolated enum TrailSource: String, Codable, CaseIterable, Sendable {
    case ontario, parksCanada

    var name: String {
        switch self {
        case .ontario: "Ontario Trail Network"
        case .parksCanada: "Parks Canada"
        }
    }

    /// The credit line each licence asks for.
    var credit: String {
        switch self {
        case .ontario: "Contains information licensed under the Open Government Licence – Ontario."
        case .parksCanada: "Contains information licensed under the Open Government Licence – Canada."
        }
    }

    var licenceURL: URL {
        switch self {
        case .ontario: URL(string: "https://www.ontario.ca/page/open-government-licence-ontario")!
        case .parksCanada: URL(string: "https://open.canada.ca/en/open-government-licence-canada")!
        }
    }

    /// The layer's query endpoint.
    var queryURL: URL {
        switch self {
        case .ontario:
            URL(string: "https://ws.lioservices.lrc.gov.on.ca/arcgis1071a/rest/services/LIO_OPEN_DATA/LIO_Open04/MapServer/19/query")!
        case .parksCanada:
            URL(string: "https://services2.arcgis.com/wCOMu5IS7YdSyPNx/arcgis/rest/services/vw_Trails_Sentiers_APCA_V2_FGP/FeatureServer/0/query")!
        }
    }

    fileprivate var idField: String { "OBJECTID" }
    fileprivate var nameField: String { self == .ontario ? "TRAIL_NAME" : "Name_Official_e" }

    fileprivate var listFields: [String] {
        switch self {
        case .ontario: ["OBJECTID", "TRAIL_NAME", "TRAIL_LENGTH_KM", "TRAIL_ASSOCIATION", "PERMITTED_USES", "TRAIL_ASSOCIATION_WEBSITE"]
        case .parksCanada: ["OBJECTID", "Name_Official_e", "Trail_system_reseau_de_sentiers", "Shape__Length", "URL_e"]
        }
    }

    /// Only trails you can walk: Ontario's network also lists bike lanes and snowmobile routes.
    fileprivate var whereClause: String {
        switch self {
        case .ontario: "PERMITTED_USES LIKE '%Hiking%'"
        case .parksCanada: "Name_Official_e IS NOT NULL"
        }
    }
}

/// A trail's published difficulty (Parks Canada's summer rating), shown as an effort colour when
/// the route has no elevations to work it out from.
nonisolated enum TrailRating: String, Codable, Sendable {
    case easy, moderate, difficult

    init?(text: String?) {
        guard let text = text?.lowercased() else { return nil }
        if text.contains("difficult") || text.contains("difficile") || text.contains("strenuous") || text.contains("hard") {
            self = .difficult
        } else if text.contains("moderate") || text.contains("modéré") || text.contains("intermediate") {
            self = .moderate
        } else if text.contains("easy") || text.contains("facile") {
            self = .easy
        } else {
            return nil
        }
    }

    var effort: Effort {
        switch self {
        case .easy: .easy
        case .moderate: .moderate
        case .difficult: .hard
        }
    }

    var title: String {
        switch self {
        case .easy: "Easy"
        case .moderate: "Moderate"
        case .difficult: "Difficult"
        }
    }
}

/// A trail that can be downloaded: name, length and who runs it. No route yet.
nonisolated struct OpenTrail: Identifiable, Hashable, @unchecked Sendable {
    let source: TrailSource
    let name: String
    /// The layer's record IDs that make up this trail (Parks Canada splits trails into sections).
    let objectIDs: [Int]
    let length: CLLocationDistance?
    let manager: String?
    let uses: String?
    let website: URL?
    /// Parks Canada's summer difficulty, when it has one.
    var rating: TrailRating? = nil
    /// Roughly where it is, from a very simplified shape, to sort by distance.
    let nearest: CLLocationCoordinate2D?

    var id: String { "\(source.rawValue)|\(name)" }

    static func == (a: OpenTrail, b: OpenTrail) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// A downloaded trail, kept on this iPhone.
nonisolated struct SavedTrail: Codable, Identifiable, Hashable, Sendable {
    let source: TrailSource
    let name: String
    let length: CLLocationDistance?
    let manager: String?
    let uses: String?
    let website: URL?
    let savedAt: Date
    /// The route as one or more lines of [latitude, longitude] or [latitude, longitude, elevation in m].
    let lines: [[[Double]]]
    /// Parks Canada's difficulty, when it has one (older downloads have none).
    var rating: TrailRating? = nil

    var id: String { "\(source.rawValue)|\(name)" }

    var coordinateLines: [[CLLocationCoordinate2D]] {
        lines.map { $0.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil } }
    }

    /// The route in effort colours (see `TrailEffort`).
    var effortRuns: [TrailRun] { TrailEffort.runs(lines: lines, rating: rating) }

    /// Where the route starts, to fly the map there.
    var start: CLLocationCoordinate2D? { coordinateLines.first?.first }
}

enum OpenTrailError: LocalizedError {
    case unreachable(TrailSource)
    case empty

    var errorDescription: String? {
        switch self {
        case .unreachable(let source): "\(source.name) couldn't be reached. Check the connection and try again."
        case .empty: "This trail has no route to download."
        }
    }
}

/// Talks to the two open data services: a list for an area (names and lengths, no routes) and one
/// trail's route on request. Sends only the area or the trail's ID; nothing about you.
nonisolated enum OpenTrailService {
    /// Trails within `radius` of `center` from every source, nearest first. A source that fails is
    /// left out rather than failing the whole list.
    static func nearby(center: CLLocationCoordinate2D, radius: CLLocationDistance) async -> (trails: [OpenTrail], failed: [TrailSource]) {
        // The same list for the same area within 15 minutes (opening Trails & Parks again, or a
        // trail's card), instead of asking the services again.
        let key = NearbyCache.key(center: center, radius: radius)
        if let cached = await NearbyCache.shared.get(key) { return (cached, []) }
        let result = await lookUp(center: center, radius: radius)
        if result.failed.isEmpty { await NearbyCache.shared.set(key, result.trails) }
        return result
    }

    private static func lookUp(center: CLLocationCoordinate2D, radius: CLLocationDistance) async -> (trails: [OpenTrail], failed: [TrailSource]) {
        await withTaskGroup(of: (TrailSource, [OpenTrail]?).self) { group in
            for source in TrailSource.allCases {
                group.addTask { (source, try? await list(source, center: center, radius: radius)) }
            }
            var trails: [OpenTrail] = []
            var failed: [TrailSource] = []
            for await (source, result) in group {
                if let result { trails += result } else { failed.append(source) }
            }
            let here = CLLocation(latitude: center.latitude, longitude: center.longitude)
            func distance(_ t: OpenTrail) -> Double {
                t.nearest.map { here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) } ?? .greatestFiniteMagnitude
            }
            return (trails.sorted { distance($0) < distance($1) }, failed)
        }
    }

    /// Distance from `center` to a trail, by its rough shape.
    static func distance(from center: CLLocationCoordinate2D, to trail: OpenTrail) -> CLLocationDistance? {
        trail.nearest.map {
            CLLocation(latitude: center.latitude, longitude: center.longitude)
                .distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))
        }
    }

    private static func list(_ source: TrailSource, center: CLLocationCoordinate2D, radius: CLLocationDistance) async throws -> [OpenTrail] {
        let dLat = radius / 111_320
        let dLon = radius / (111_320 * max(0.2, cos(center.latitude * .pi / 180)))
        let envelope = [center.longitude - dLon, center.latitude - dLat, center.longitude + dLon, center.latitude + dLat]
            .map { String(format: "%.5f", $0) }.joined(separator: ",")
        let features = try await query(source, items: [
            URLQueryItem(name: "where", value: source.whereClause),
            URLQueryItem(name: "geometry", value: envelope),
            URLQueryItem(name: "geometryType", value: "esriGeometryEnvelope"),
            URLQueryItem(name: "inSR", value: "4326"),
            URLQueryItem(name: "spatialRel", value: "esriSpatialRelIntersects"),
            // Parks Canada: every field, so its summer difficulty comes along whatever it's called.
            URLQueryItem(name: "outFields", value: source == .parksCanada ? "*" : source.listFields.joined(separator: ",")),
            // A very rough shape (about 1 km detail), only to sort by distance; the real route
            // comes when you download.
            URLQueryItem(name: "returnGeometry", value: "true"),
            URLQueryItem(name: "maxAllowableOffset", value: "0.01"),
            URLQueryItem(name: "geometryPrecision", value: "3"),
            URLQueryItem(name: "outSR", value: "4326"),
            URLQueryItem(name: "resultRecordCount", value: "300"),
        ])

        // Parks Canada lists each section of a trail separately: one row per trail name.
        var byName: [String: OpenTrail] = [:]
        let here = CLLocation(latitude: center.latitude, longitude: center.longitude)
        for feature in features {
            let a = feature.attributes
            guard let name = (a[source.nameField] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty,
                  let objectID = (a[source.idField] as? NSNumber)?.intValue else { continue }
            let length: Double? = switch source {
            case .ontario: (a["TRAIL_LENGTH_KM"] as? NSNumber).map { $0.doubleValue * 1_000 }
            case .parksCanada: (a["Shape__Length"] as? NSNumber)?.doubleValue
            }
            let manager = (source == .ontario ? a["TRAIL_ASSOCIATION"] : a["Trail_system_reseau_de_sentiers"]) as? String
            let website = ((source == .ontario ? a["TRAIL_ASSOCIATION_WEBSITE"] : a["URL_e"]) as? String)
                .flatMap { $0.hasPrefix("http") ? URL(string: $0) : URL(string: "https://\($0)") }
            let nearest = feature.lines.flatMap { $0 }.min {
                here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))
                    < here.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
            }
            let rating = TrailRating(text: a.first { $0.key.hasPrefix("Summer_Classification") }?.value as? String)
            if let existing = byName[name] {
                let closer = [existing.nearest, nearest].compactMap { $0 }.min {
                    here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))
                        < here.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
                }
                byName[name] = OpenTrail(
                    source: source, name: name, objectIDs: existing.objectIDs + [objectID],
                    length: source == .parksCanada ? (existing.length ?? 0) + (length ?? 0) : existing.length ?? length,
                    manager: existing.manager ?? manager, uses: existing.uses ?? a["PERMITTED_USES"] as? String,
                    website: existing.website ?? website, rating: existing.rating ?? rating, nearest: closer)
            } else {
                byName[name] = OpenTrail(source: source, name: name, objectIDs: [objectID], length: length,
                                         manager: manager, uses: a["PERMITTED_USES"] as? String,
                                         website: website, rating: rating, nearest: nearest)
            }
        }
        return Array(byName.values)
    }

    /// Downloads a trail's full route, to keep.
    static func download(_ trail: OpenTrail) async throws -> SavedTrail {
        let lines = try await route(trail, simplified: false)
        return SavedTrail(source: trail.source, name: trail.name, length: trail.length, manager: trail.manager,
                          uses: trail.uses, website: trail.website, savedAt: Date(), lines: lines, rating: trail.rating)
    }

    /// A trail's route as lines of [latitude, longitude] or [latitude, longitude, elevation]. Simplified
    /// (about 5 m of detail) for the preview in a trail's details, which is kept in memory only
    /// (Miguel, Dec 20 2026); full detail for Download.
    static func route(_ trail: OpenTrail, simplified: Bool) async throws -> [[[Double]]] {
        var items = [
            URLQueryItem(name: "objectIds", value: trail.objectIDs.map(String.init).joined(separator: ",")),
            URLQueryItem(name: "outFields", value: "OBJECTID"),
            URLQueryItem(name: "returnGeometry", value: "true"),
            URLQueryItem(name: "returnZ", value: "true"),
            URLQueryItem(name: "outSR", value: "4326"),
            URLQueryItem(name: "geometryPrecision", value: "6"),
        ]
        if simplified { items.append(URLQueryItem(name: "maxAllowableOffset", value: "0.00005")) }
        let features = try await query(trail.source, items: items)
        let lines = features.flatMap(\.points).filter { $0.count > 1 }
        guard !lines.isEmpty else { throw OpenTrailError.empty }
        return lines
    }

    // MARK: - ArcGIS query

    private struct Feature {
        let attributes: [String: Any]
        /// Each path as [latitude, longitude] or [latitude, longitude, elevation].
        let points: [[[Double]]]

        var lines: [[CLLocationCoordinate2D]] {
            points.map { $0.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) } }
        }
    }

    private static func query(_ source: TrailSource, items: [URLQueryItem]) async throws -> [Feature] {
        var components = URLComponents(url: source.queryURL, resolvingAgainstBaseURL: false)!
        components.queryItems = items + [URLQueryItem(name: "f", value: "json")]
        var request = URLRequest(url: components.url!, timeoutInterval: 20)
        // No cookies or caches shared with anything else: just the question.
        request.httpShouldHandleCookies = false
        let session = URLSession(configuration: .ephemeral)
        let data: Data
        do {
            let (body, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw OpenTrailError.unreachable(source) }
            data = body
        } catch {
            throw OpenTrailError.unreachable(source)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = json["features"] as? [[String: Any]] else { throw OpenTrailError.unreachable(source) }
        return features.map { feature in
            let attributes = feature["attributes"] as? [String: Any] ?? [:]
            let paths = (feature["geometry"] as? [String: Any])?["paths"] as? [[[Double]]] ?? []
            // ArcGIS gives [x, y] or [x, y, z]; keep a real elevation, drop the "no value" ones.
            let points = paths.map { path in
                path.compactMap { p -> [Double]? in
                    guard p.count >= 2 else { return nil }
                    if p.count >= 3, p[2].isFinite, abs(p[2]) < 9_000 { return [p[1], p[0], p[2]] }
                    return [p[1], p[0]]
                }
            }
            return Feature(attributes: attributes, points: points)
        }
    }
}

/// Downloaded trails, as small files on this iPhone (complete file protection), one per trail.
@MainActor
@Observable
final class SavedTrailStore {
    static let shared = SavedTrailStore()

    private(set) var trails: [SavedTrail] = []

    private static var folder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Trails", isDirectory: true)
    }

    init() { load() }

    func isSaved(_ trail: OpenTrail) -> Bool { trails.contains { $0.id == trail.id } }

    func save(_ trail: SavedTrail) throws {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(trail)
        try data.write(to: url(for: trail.id), options: [.atomic, .completeFileProtection])
        trails.removeAll { $0.id == trail.id }
        trails.insert(trail, at: 0)
    }

    func delete(_ trail: SavedTrail) {
        try? FileManager.default.removeItem(at: url(for: trail.id))
        trails.removeAll { $0.id == trail.id }
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: Self.folder)
        trails = []
    }

    private func load() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        trails = files.compactMap { try? JSONDecoder().decode(SavedTrail.self, from: Data(contentsOf: $0)) }
            .sorted { $0.savedAt > $1.savedAt }
    }

    private func url(for id: String) -> URL {
        let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? UUID().uuidString
        return Self.folder.appendingPathComponent(safe).appendingPathExtension("json")
    }
}

/// One stretch of a trail drawn in one colour: an effort level, or nil for "effort not known".
nonisolated struct TrailRun: Sendable {
    let effort: Effort?
    let coordinates: [CLLocationCoordinate2D]
}

/// Effort colours for a trail before you walk it (Miguel, Dec 20 2026: "color coded based on the
/// effort when this information is available").
///
/// - With elevations along the route: each stretch of about 100 m gets the effort of walking it at an
///   ordinary pace (1.25 m/s) with its climb, by the same rule as recorded walks (`Effort`).
/// - Otherwise with a published difficulty (Parks Canada): the whole trail in that effort.
/// - Otherwise: one neutral colour.
nonisolated enum TrailEffort {
    /// How it was worked out, for the legend.
    enum Basis: Equatable { case elevation, rating(TrailRating), none }

    static let walkingSpeed = 1.25

    static func basis(lines: [[[Double]]], rating: TrailRating?) -> Basis {
        if hasElevation(lines) { return .elevation }
        if let rating { return .rating(rating) }
        return .none
    }

    static func runs(lines: [[[Double]]], rating: TrailRating?) -> [TrailRun] {
        let coords = lines.map { $0.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil } }
        guard hasElevation(lines) else {
            return coords.filter { $0.count > 1 }.map { TrailRun(effort: rating?.effort, coordinates: $0) }
        }
        var runs: [TrailRun] = []
        for line in lines where line.count > 1 {
            var current: (effort: Effort, coords: [CLLocationCoordinate2D])?
            var chunk: [[Double]] = [line[0]]
            var chunkLength = 0.0
            func close() {
                guard chunk.count > 1 else { return }
                let rise = (chunk.last?[safe: 2] ?? 0) - (chunk.first?[safe: 2] ?? 0)
                let effort = Effort(speed: walkingSpeed, grade: chunkLength > 0 ? rise / chunkLength : 0)
                let points = chunk.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
                if var run = current, run.effort == effort {
                    run.coords += points.dropFirst()
                    current = run
                } else {
                    if let run = current { runs.append(TrailRun(effort: run.effort, coordinates: run.coords)) }
                    current = (effort, points)
                }
                chunk = [chunk[chunk.count - 1]]
                chunkLength = 0
            }
            for point in line.dropFirst() {
                let last = chunk[chunk.count - 1]
                chunkLength += CLLocation(latitude: last[0], longitude: last[1])
                    .distance(from: CLLocation(latitude: point[0], longitude: point[1]))
                chunk.append(point)
                if chunkLength >= 100 { close() }
            }
            close()
            if let run = current { runs.append(TrailRun(effort: run.effort, coordinates: run.coords)) }
        }
        return runs
    }

    /// Elevations on most points, and not all the same (a flat "0" layer isn't real elevation).
    static func hasElevation(_ lines: [[[Double]]]) -> Bool {
        let points = lines.flatMap { $0 }
        let zs = points.compactMap { $0.count >= 3 ? $0[2] : nil }
        guard !points.isEmpty, Double(zs.count) >= Double(points.count) * 0.8,
              let low = zs.min(), let high = zs.max() else { return false }
        return high - low >= 2
    }
}

private extension Array where Element == Double {
    nonisolated subscript(safe index: Int) -> Double? { indices.contains(index) ? self[index] : nil }
}

/// Nearby trail lists kept in memory for 15 minutes, keyed by the area (centre rounded to about
/// 100 m, and the radius). Never written to disk.
actor NearbyCache {
    static let shared = NearbyCache()
    private var entries: [String: (date: Date, trails: [OpenTrail])] = [:]

    static func key(center: CLLocationCoordinate2D, radius: CLLocationDistance) -> String {
        String(format: "%.3f,%.3f,%.0f", center.latitude, center.longitude, radius)
    }

    func get(_ key: String) -> [OpenTrail]? {
        guard let entry = entries[key], Date().timeIntervalSince(entry.date) < 900 else { return nil }
        return entry.trails
    }

    func set(_ key: String, _ trails: [OpenTrail]) {
        entries = entries.filter { Date().timeIntervalSince($0.value.date) < 900 }
        entries[key] = (Date(), trails)
    }
}
