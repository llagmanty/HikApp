import CoreLocation
import Foundation

/// A city's best-known sight, for the 3D satellite view behind the start screen.
///
/// The list is built into the app, so choosing a landmark needs no network call and no place search:
/// only the map imagery is downloaded, as on every other map in the app.
nonisolated struct Landmark: Equatable, Sendable {
    let name: String
    let city: String
    /// Metro population in millions, to prefer the biggest nearby city.
    let population: Double
    let latitude: Double
    let longitude: Double
    /// Camera distance in metres; tall towers need more room.
    var distance: Double = 1_100

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }

    /// First-time users, and anyone whose last place is unknown, see the CN Tower.
    static let cnTower = Landmark(name: "CN Tower", city: "Toronto", population: 6.7,
                                  latitude: 43.6426, longitude: -79.3876, distance: 2_500)   // aimed where Apple's 3D tower stands

    /// How far away a bigger city still wins over a closer one.
    static let nearbyRadius: CLLocationDistance = 150_000

    /// The biggest city within 150 km of the place; if none is that close, the nearest one.
    static func pick(near place: CLLocation?) -> Landmark {
        guard let place else { return cnTower }
        let nearby = all.filter { $0.location.distance(from: place) <= nearbyRadius }
        if let biggest = nearby.max(by: { $0.population < $1.population }) { return biggest }
        return all.min(by: { $0.location.distance(from: place) < $1.location.distance(from: place) }) ?? cnTower
    }

    // MARK: - Last place

    static let lastPlaceKey = "lastPlace"

    /// Remembers roughly where the app was last used (to about 1 km), on this phone only.
    static func rememberLastPlace(_ location: CLLocation, defaults: UserDefaults = .standard) {
        let rounded = [location.coordinate.latitude, location.coordinate.longitude].map { ($0 * 100).rounded() / 100 }
        defaults.set(rounded, forKey: lastPlaceKey)
    }

    static func lastPlace(defaults: UserDefaults = .standard) -> CLLocation? {
        guard let pair = defaults.array(forKey: lastPlaceKey) as? [Double], pair.count == 2 else { return nil }
        return CLLocation(latitude: pair[0], longitude: pair[1])
    }

    // MARK: - The list

    static let all: [Landmark] = [
        // Canada
        cnTower,
        Landmark(name: "Olympic Stadium", city: "Montréal", population: 4.3, latitude: 45.5579, longitude: -73.5515, distance: 1_400),
        Landmark(name: "Canada Place", city: "Vancouver", population: 2.6, latitude: 49.2888, longitude: -123.1111),
        Landmark(name: "Parliament Hill", city: "Ottawa", population: 1.5, latitude: 45.4236, longitude: -75.7009),
        Landmark(name: "Calgary Tower", city: "Calgary", population: 1.6, latitude: 51.0443, longitude: -114.0631),
        Landmark(name: "Alberta Legislature", city: "Edmonton", population: 1.5, latitude: 53.5334, longitude: -113.5065),
        Landmark(name: "Château Frontenac", city: "Québec City", population: 0.84, latitude: 46.8118, longitude: -71.2050),
        Landmark(name: "Museum for Human Rights", city: "Winnipeg", population: 0.85, latitude: 49.8908, longitude: -97.1306),
        Landmark(name: "Citadel Hill", city: "Halifax", population: 0.48, latitude: 44.6476, longitude: -63.5806),
        Landmark(name: "Parliament Buildings", city: "Victoria", population: 0.4, latitude: 48.4198, longitude: -123.3703),
        Landmark(name: "Signal Hill", city: "St. John's", population: 0.21, latitude: 47.5696, longitude: -52.6820),
        // United States
        Landmark(name: "Empire State Building", city: "New York", population: 19.5, latitude: 40.7484, longitude: -73.9857, distance: 1_600),
        Landmark(name: "Hollywood Sign", city: "Los Angeles", population: 13.0, latitude: 34.1341, longitude: -118.3215, distance: 1_400),
        Landmark(name: "Willis Tower", city: "Chicago", population: 9.4, latitude: 41.8789, longitude: -87.6359, distance: 1_600),
        Landmark(name: "Golden Gate Bridge", city: "San Francisco", population: 4.7, latitude: 37.8199, longitude: -122.4783, distance: 2_200),
        Landmark(name: "Space Needle", city: "Seattle", population: 4.0, latitude: 47.6205, longitude: -122.3493, distance: 1_300),
        Landmark(name: "US Capitol", city: "Washington", population: 6.3, latitude: 38.8899, longitude: -77.0091),
        Landmark(name: "State House", city: "Boston", population: 4.9, latitude: 42.3588, longitude: -71.0638),
        Landmark(name: "Independence Hall", city: "Philadelphia", population: 6.2, latitude: 39.9489, longitude: -75.1500),
        Landmark(name: "Ocean Drive", city: "Miami", population: 6.1, latitude: 25.7820, longitude: -80.1310),
        Landmark(name: "Centennial Olympic Park", city: "Atlanta", population: 6.2, latitude: 33.7604, longitude: -84.3933),
        Landmark(name: "Reunion Tower", city: "Dallas", population: 7.9, latitude: 32.7755, longitude: -96.8089),
        Landmark(name: "Space Center", city: "Houston", population: 7.3, latitude: 29.5519, longitude: -95.0981),
        Landmark(name: "State Capitol", city: "Denver", population: 3.0, latitude: 39.7393, longitude: -104.9848),
        Landmark(name: "Camelback Mountain", city: "Phoenix", population: 5.0, latitude: 33.5151, longitude: -111.9619, distance: 2_200),
        Landmark(name: "The Strip", city: "Las Vegas", population: 2.3, latitude: 36.1126, longitude: -115.1767, distance: 1_400),
        Landmark(name: "Balboa Park", city: "San Diego", population: 3.3, latitude: 32.7316, longitude: -117.1510),
        Landmark(name: "Renaissance Center", city: "Detroit", population: 4.3, latitude: 42.3293, longitude: -83.0398, distance: 1_300),
        Landmark(name: "Stone Arch Bridge", city: "Minneapolis", population: 3.7, latitude: 44.9806, longitude: -93.2531),
        Landmark(name: "Gateway Arch", city: "St. Louis", population: 2.8, latitude: 38.6247, longitude: -90.1848, distance: 1_300),
        Landmark(name: "Jackson Square", city: "New Orleans", population: 1.3, latitude: 29.9575, longitude: -90.0637),
        Landmark(name: "Horseshoe Falls", city: "Niagara Falls", population: 1.1, latitude: 43.0799, longitude: -79.0747, distance: 1_500),
        Landmark(name: "Diamond Head", city: "Honolulu", population: 1.0, latitude: 21.2620, longitude: -157.8060, distance: 2_500),
        // Latin America
        Landmark(name: "Palacio de Bellas Artes", city: "Mexico City", population: 22.0, latitude: 19.4352, longitude: -99.1412),
        Landmark(name: "Christ the Redeemer", city: "Rio de Janeiro", population: 13.6, latitude: -22.9519, longitude: -43.2105, distance: 1_300),
        Landmark(name: "Paulista Avenue", city: "São Paulo", population: 22.0, latitude: -23.5614, longitude: -46.6559),
        Landmark(name: "Obelisco", city: "Buenos Aires", population: 15.0, latitude: -34.6037, longitude: -58.3816),
        Landmark(name: "Plaza Mayor", city: "Lima", population: 11.0, latitude: -12.0453, longitude: -77.0311),
        Landmark(name: "Monserrate", city: "Bogotá", population: 11.0, latitude: 4.6058, longitude: -74.0560, distance: 2_000),
        Landmark(name: "San Cristóbal Hill", city: "Santiago", population: 7.0, latitude: -33.4255, longitude: -70.6337, distance: 2_000),
        // Europe
        Landmark(name: "Tower Bridge", city: "London", population: 14.0, latitude: 51.5055, longitude: -0.0754),
        Landmark(name: "Eiffel Tower", city: "Paris", population: 11.0, latitude: 48.8584, longitude: 2.2945, distance: 1_500),
        Landmark(name: "Colosseum", city: "Rome", population: 4.3, latitude: 41.8902, longitude: 12.4922),
        Landmark(name: "Royal Palace", city: "Madrid", population: 6.7, latitude: 40.4180, longitude: -3.7143),
        Landmark(name: "Sagrada Família", city: "Barcelona", population: 5.6, latitude: 41.4036, longitude: 2.1744),
        Landmark(name: "Brandenburg Gate", city: "Berlin", population: 6.0, latitude: 52.5163, longitude: 13.3777),
        Landmark(name: "Rijksmuseum", city: "Amsterdam", population: 2.5, latitude: 52.3600, longitude: 4.8852),
        Landmark(name: "Acropolis", city: "Athens", population: 3.6, latitude: 37.9715, longitude: 23.7257),
        Landmark(name: "Hagia Sophia", city: "Istanbul", population: 15.6, latitude: 41.0086, longitude: 28.9802),
        Landmark(name: "Red Square", city: "Moscow", population: 12.6, latitude: 55.7539, longitude: 37.6208),
        Landmark(name: "Belém Tower", city: "Lisbon", population: 2.9, latitude: 38.6916, longitude: -9.2160),
        Landmark(name: "Charles Bridge", city: "Prague", population: 1.3, latitude: 50.0865, longitude: 14.4114),
        Landmark(name: "Duomo", city: "Milan", population: 3.2, latitude: 45.4642, longitude: 9.1916),
        // Asia, Middle East and Africa
        Landmark(name: "Tokyo Tower", city: "Tokyo", population: 37.0, latitude: 35.6586, longitude: 139.7454, distance: 1_400),
        Landmark(name: "N Seoul Tower", city: "Seoul", population: 25.0, latitude: 37.5512, longitude: 126.9882, distance: 1_600),
        Landmark(name: "Forbidden City", city: "Beijing", population: 21.0, latitude: 39.9163, longitude: 116.3972, distance: 1_800),
        Landmark(name: "Oriental Pearl Tower", city: "Shanghai", population: 28.0, latitude: 31.2397, longitude: 121.4998, distance: 1_600),
        Landmark(name: "Victoria Harbour", city: "Hong Kong", population: 7.5, latitude: 22.2930, longitude: 114.1694, distance: 2_000),
        Landmark(name: "Marina Bay Sands", city: "Singapore", population: 6.0, latitude: 1.2834, longitude: 103.8607, distance: 1_400),
        Landmark(name: "Burj Khalifa", city: "Dubai", population: 3.5, latitude: 25.1972, longitude: 55.2744, distance: 2_200),
        Landmark(name: "Gateway of India", city: "Mumbai", population: 21.0, latitude: 18.9220, longitude: 72.8347),
        Landmark(name: "India Gate", city: "Delhi", population: 32.0, latitude: 28.6129, longitude: 77.2295),
        Landmark(name: "Wat Arun", city: "Bangkok", population: 11.0, latitude: 13.7437, longitude: 100.4888),
        Landmark(name: "Petronas Towers", city: "Kuala Lumpur", population: 8.0, latitude: 3.1579, longitude: 101.7116, distance: 1_600),
        Landmark(name: "Osaka Castle", city: "Osaka", population: 19.0, latitude: 34.6873, longitude: 135.5262),
        Landmark(name: "Taipei 101", city: "Taipei", population: 7.0, latitude: 25.0340, longitude: 121.5645, distance: 1_800),
        Landmark(name: "National Monument", city: "Jakarta", population: 34.0, latitude: -6.1754, longitude: 106.8272),
        Landmark(name: "Pyramids of Giza", city: "Cairo", population: 22.0, latitude: 29.9792, longitude: 31.1342, distance: 1_800),
        Landmark(name: "Table Mountain", city: "Cape Town", population: 4.8, latitude: -33.9628, longitude: 18.4098, distance: 3_000),
        // Oceania
        Landmark(name: "Sydney Opera House", city: "Sydney", population: 5.3, latitude: -33.8568, longitude: 151.2153),
        Landmark(name: "Flinders Street Station", city: "Melbourne", population: 5.0, latitude: -37.8183, longitude: 144.9671),
        Landmark(name: "Sky Tower", city: "Auckland", population: 1.7, latitude: -36.8485, longitude: 174.7622, distance: 1_400),
    ]
}
