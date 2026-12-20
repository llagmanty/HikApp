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
    /// The route as one or more lines of [latitude, longitude] pairs.
    let lines: [[[Double]]]

    var id: String { "\(source.rawValue)|\(name)" }

    var coordinateLines: [[CLLocationCoordinate2D]] {
        lines.map { $0.compactMap { $0.count == 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil } }
    }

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
            URLQueryItem(name: "outFields", value: source.listFields.joined(separator: ",")),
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
            if let existing = byName[name] {
                let closer = [existing.nearest, nearest].compactMap { $0 }.min {
                    here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))
                        < here.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
                }
                byName[name] = OpenTrail(
                    source: source, name: name, objectIDs: existing.objectIDs + [objectID],
                    length: source == .parksCanada ? (existing.length ?? 0) + (length ?? 0) : existing.length ?? length,
                    manager: existing.manager ?? manager, uses: existing.uses ?? a["PERMITTED_USES"] as? String,
                    website: existing.website ?? website, nearest: closer)
            } else {
                byName[name] = OpenTrail(source: source, name: name, objectIDs: [objectID], length: length,
                                         manager: manager, uses: a["PERMITTED_USES"] as? String,
                                         website: website, nearest: nearest)
            }
        }
        return Array(byName.values)
    }

    /// Downloads a trail's full route.
    static func download(_ trail: OpenTrail) async throws -> SavedTrail {
        let features = try await query(trail.source, items: [
            URLQueryItem(name: "objectIds", value: trail.objectIDs.map(String.init).joined(separator: ",")),
            URLQueryItem(name: "outFields", value: "OBJECTID"),
            URLQueryItem(name: "returnGeometry", value: "true"),
            URLQueryItem(name: "outSR", value: "4326"),
            URLQueryItem(name: "geometryPrecision", value: "6"),
        ])
        let lines = features.flatMap(\.lines).filter { $0.count > 1 }
        guard !lines.isEmpty else { throw OpenTrailError.empty }
        return SavedTrail(source: trail.source, name: trail.name, length: trail.length, manager: trail.manager,
                          uses: trail.uses, website: trail.website, savedAt: Date(),
                          lines: lines.map { $0.map { [$0.latitude, $0.longitude] } })
    }

    // MARK: - ArcGIS query

    private struct Feature {
        let attributes: [String: Any]
        let lines: [[CLLocationCoordinate2D]]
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
            let lines = paths.map { $0.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) : nil } }
            return Feature(attributes: attributes, lines: lines)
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
