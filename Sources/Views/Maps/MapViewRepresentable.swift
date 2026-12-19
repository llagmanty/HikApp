import SwiftUI
import MapKit
import CoreLocation

/// The soft, wide line drawn under the route to make it glow.
nonisolated final class RouteGlow: MKPolyline {}

/// A dark wash over satellite imagery, under the roads' labels, so the route stands out (dark mode).
nonisolated final class ImageryDimmer: MKPolygon {}

/// A mono tag on the map: start, finish, or a kilometre or mile marker.
nonisolated final class TagAnnotation: NSObject, MKAnnotation {
    enum Kind { case start, finish, marker }
    let coordinate: CLLocationCoordinate2D
    let kind: Kind
    let text: String

    init(coordinate: CLLocationCoordinate2D, kind: Kind, text: String) {
        self.coordinate = coordinate
        self.kind = kind
        self.text = text
    }
}

/// Mono uppercase text on a near-black box with a thin coloured bar, like the Tesar map callouts.
final class TagAnnotationView: MKAnnotationView {
    private let label = UILabel()
    private let bar = UIView()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        backgroundColor = .tagBackground
        layer.cornerRadius = 3
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
        label.font = .monospacedSystemFont(ofSize: 10, weight: .medium)
        label.textColor = .tagText
        addSubview(bar)
        addSubview(label)
        displayPriority = .required
        collisionMode = .rectangle
        configure()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var annotation: MKAnnotation? {
        didSet { configure() }
    }

    private func configure() {
        guard let tag = annotation as? TagAnnotation else { return }
        label.attributedText = NSAttributedString(string: tag.text.uppercased(), attributes: [.kern: 0.8])
        label.sizeToFit()
        let barWidth: CGFloat = tag.kind == .marker ? 0 : 2
        bar.backgroundColor = tag.kind == .finish ? .finishRed : .appAccent
        bar.frame = CGRect(x: 0, y: 0, width: barWidth, height: 20)
        label.frame = CGRect(x: barWidth + 6, y: (20 - label.bounds.height) / 2, width: label.bounds.width, height: label.bounds.height)
        frame = CGRect(x: 0, y: 0, width: label.frame.maxX + 6, height: 20)
        // Markers sit on the line; start and finish sit just above their point.
        centerOffset = tag.kind == .marker ? .zero : CGPoint(x: 0, y: -16)
        accessibilityLabel = tag.text
        isAccessibilityElement = true
    }
}

/// Map look shared by every map in the app.
/// Dark mode: satellite imagery with a dark green wash (Tesar). Light mode: the muted standard map (Sage Porcelain).
/// No places of interest. The route is a pale line with a soft glow, with mono tags for start, finish and each km or mile.
enum MapLook {
    static func apply(to map: MKMapView, dark: Bool) {
        if dark {
            let configuration = MKHybridMapConfiguration(elevationStyle: .realistic)
            configuration.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = configuration
        } else {
            let configuration = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted)
            configuration.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = configuration
        }
        map.overrideUserInterfaceStyle = dark ? .dark : .light
        map.showsCompass = false
        map.showsScale = false
    }

    /// Removes the route drawing and draws it again: wash (dark mode), lines, and tags.
    static func draw(_ segments: [[CLLocationCoordinate2D]], on map: MKMapView, dark: Bool, units: UnitSystem, finished: Bool) {
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations.filter { $0 is TagAnnotation })
        if dark {
            let world = MKMapRect.world
            var corners = [
                MKMapPoint(x: world.minX, y: world.minY), MKMapPoint(x: world.maxX, y: world.minY),
                MKMapPoint(x: world.maxX, y: world.maxY), MKMapPoint(x: world.minX, y: world.maxY),
            ]
            map.addOverlay(ImageryDimmer(points: &corners, count: 4), level: .aboveRoads)
        }
        for line in segments where line.count > 1 {
            map.addOverlay(RouteGlow(coordinates: line, count: line.count), level: .aboveRoads)
            map.addOverlay(MKPolyline(coordinates: line, count: line.count), level: .aboveRoads)
        }
        let interval = units.resolved() == .imperial ? UnitSystem.metresPerMile : 1_000
        let unit = units.distanceUnit
        var tags = RouteGeometry.markers(along: segments, every: interval).map {
            TagAnnotation(coordinate: $0.coordinate, kind: .marker, text: "\($0.number) \(unit)")
        }
        if let first = segments.first(where: { !$0.isEmpty })?.first {
            tags.append(TagAnnotation(coordinate: first, kind: .start, text: "Start"))
        }
        if finished, let last = segments.last(where: { !$0.isEmpty })?.last, segments.joined().count > 1 {
            tags.append(TagAnnotation(coordinate: last, kind: .finish, text: "Finish"))
        }
        map.addAnnotations(tags)
    }

    /// `dark` is passed in, not read from the map: right after a style change the map's traits can still be the old ones.
    static func renderer(for overlay: MKOverlay, dark: Bool) -> MKOverlayRenderer {
        let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        if let dimmer = overlay as? ImageryDimmer {
            let renderer = MKPolygonRenderer(polygon: dimmer)
            renderer.fillColor = UIColor(hex: 0x0B1514, alpha: 0.5)
            return renderer
        }
        guard let polyline = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
        let renderer = MKPolylineRenderer(polyline: polyline)
        renderer.lineCap = .round
        renderer.lineJoin = .round
        if polyline is RouteGlow {
            renderer.strokeColor = UIColor.routeGlow.resolvedColor(with: traits)
            renderer.lineWidth = 14
        } else {
            renderer.strokeColor = UIColor.routeLine.resolvedColor(with: traits)
            renderer.lineWidth = 3.5
        }
        return renderer
    }

    static func view(for annotation: MKAnnotation, in map: MKMapView) -> MKAnnotationView? {
        guard annotation is TagAnnotation else { return nil }
        let id = "tag"
        let view = map.dequeueReusableAnnotationView(withIdentifier: id) as? TagAnnotationView
            ?? TagAnnotationView(annotation: annotation, reuseIdentifier: id)
        view.annotation = annotation
        return view
    }
}

/// Live map during a session. Follows the user until they move the map; `isFollowing` turns
/// false then, and setting it back to true re-centres.
struct MapViewRepresentable: UIViewRepresentable {
    let points: [TrackPoint]
    let currentLocation: CLLocation?
    @Binding var isFollowing: Bool
    var units: UnitSystem = .automatic

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.isPitchEnabled = true
        map.userTrackingMode = .followWithHeading

        // Compass on the right, below the island.
        let compass = MKCompassButton(mapView: map)
        compass.compassVisibility = .adaptive
        compass.translatesAutoresizingMaskIntoConstraints = false
        map.addSubview(compass)
        NSLayoutConstraint.activate([
            compass.trailingAnchor.constraint(equalTo: map.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            compass.topAnchor.constraint(equalTo: map.safeAreaLayoutGuide.topAnchor, constant: 76)
        ])
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        let dark = context.environment.colorScheme == .dark

        if coordinator.appliedDark != dark || coordinator.appliedUnits != units {
            coordinator.appliedDark = dark
            coordinator.appliedUnits = units
            MapLook.apply(to: map, dark: dark)
            coordinator.drawnPointCount = -1
        }

        if isFollowing, map.userTrackingMode == .none, map.userLocation.location != nil {
            map.setUserTrackingMode(.followWithHeading, animated: true)
        }

        // Redraw only when the route changed. One line per segment, so pauses leave a gap.
        guard coordinator.drawnPointCount != points.count else { return }
        coordinator.drawnPointCount = points.count
        // Until GPS shows the user, keep the route in view.
        if map.userLocation.location == nil, points.count > 1 {
            let coords = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            let rect = MKPolyline(coordinates: coords, count: coords.count).boundingMapRect
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 160, left: 50, bottom: 300, right: 50), animated: false)
        }
        let segments = Dictionary(grouping: points, by: \.segment)
            .sorted { $0.key < $1.key }
            .map { $0.value.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) } }
        MapLook.draw(segments, on: map, dark: dark, units: units, finished: false)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapViewRepresentable
        var appliedDark: Bool?
        var appliedUnits: UnitSystem?
        private var centeredOnce = false
        var drawnPointCount = -1

        init(parent: MapViewRepresentable) {
            self.parent = parent
        }

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard !centeredOnce, let loc = userLocation.location else { return }
            centeredOnce = true
            // 3D camera on the first real fix.
            let cam = MKMapCamera(
                lookingAtCenter: loc.coordinate,
                fromDistance: 400,
                pitch: 45,
                heading: mapView.camera.heading
            )
            mapView.setCamera(cam, animated: true)
            mapView.setUserTrackingMode(.followWithHeading, animated: false)
        }

        func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            let following = mode != .none
            // Not during a view update: tracking changes can come from updateUIView.
            Task { @MainActor [weak self] in
                guard let self, self.parent.isFollowing != following else { return }
                self.parent.isFollowing = following
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            MapLook.renderer(for: overlay, dark: appliedDark ?? false)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            MapLook.view(for: annotation, in: mapView)
        }
    }
}
