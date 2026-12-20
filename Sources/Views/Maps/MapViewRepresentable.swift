import SwiftUI
import MapKit
import CoreLocation

/// One layer of a stretch of the route in its effort colour: a wide halo, a glow, or the bright core.
nonisolated final class EffortLine: MKPolyline {
    enum Layer: Int { case halo, glow, core }
    /// `Effort` raw value, or -1 when the effort isn't known (a route without times or altitudes).
    var effortLevel = -1
    var layerKind = Layer.core.rawValue
}

/// A dark wash over satellite imagery, under the roads' labels, so the route stands out (dark mode).
nonisolated final class ImageryDimmer: MKPolygon {}

/// A marker on the route: start, finish, or a kilometre or mile, coloured by the effort there.
nonisolated final class TagAnnotation: NSObject, MKAnnotation {
    enum Kind { case start, finish, marker }
    let coordinate: CLLocationCoordinate2D
    let kind: Kind
    let text: String
    /// Marker number (1, 2, 3...) for kilometre or mile markers.
    let number: Int?
    let effort: Effort?

    init(coordinate: CLLocationCoordinate2D, kind: Kind, text: String, number: Int? = nil, effort: Effort? = nil) {
        self.coordinate = coordinate
        self.kind = kind
        self.text = text
        self.number = number
        self.effort = effort
    }
}

/// A marker like the reference's status badges: a dark glass pill with a round badge in the effort
/// colour (a flag for start and finish, the number for each km or mile) and a short label, standing
/// on a thin stem above a glowing dot on the route.
final class TagAnnotationView: MKAnnotationView {
    private let pill = UIView()
    private let badge = UIView()
    private let glyph = UIImageView()
    private let number = UILabel()
    private let label = UILabel()
    private let stem = UIView()
    private let dot = UIView()

    static let pillHeight: CGFloat = 26
    static let stemHeight: CGFloat = 10
    static let dotSize: CGFloat = 8

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        pill.backgroundColor = UIColor(hex: 0x0B1514, alpha: 0.82)
        pill.layer.cornerRadius = Self.pillHeight / 2
        pill.layer.borderWidth = 1
        badge.layer.cornerRadius = 9
        badge.layer.shadowOpacity = 0.8
        badge.layer.shadowRadius = 4
        badge.layer.shadowOffset = .zero
        glyph.contentMode = .scaleAspectFit
        glyph.tintColor = UIColor(hex: 0x0B1514)
        number.font = .monospacedDigitSystemFont(ofSize: 10, weight: .bold)
        number.textColor = UIColor(hex: 0x0B1514)
        number.textAlignment = .center
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .tagText
        dot.layer.cornerRadius = Self.dotSize / 2
        dot.layer.borderWidth = 1.5
        dot.layer.borderColor = UIColor(hex: 0x0B1514, alpha: 0.9).cgColor
        dot.layer.shadowOpacity = 1
        dot.layer.shadowRadius = 5
        dot.layer.shadowOffset = .zero
        badge.addSubview(glyph)
        badge.addSubview(number)
        pill.addSubview(badge)
        pill.addSubview(label)
        addSubview(stem)
        addSubview(dot)
        addSubview(pill)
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
        // Markers sit on satellite imagery or the map; the bright set reads on both through the dark pill.
        let color = UIColor.effort(tag.effort, darkBackdrop: true)
        pill.layer.borderColor = color.withAlphaComponent(0.5).cgColor
        badge.backgroundColor = color
        badge.layer.shadowColor = color.cgColor
        stem.backgroundColor = color.withAlphaComponent(0.8)
        dot.backgroundColor = color
        dot.layer.shadowColor = color.cgColor

        switch tag.kind {
        case .start, .finish:
            let name = tag.kind == .start ? "flag.fill" : "flag.checkered"
            glyph.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold))
            glyph.isHidden = false
            number.isHidden = true
        case .marker:
            number.text = tag.number.map(String.init) ?? ""
            number.isHidden = false
            glyph.isHidden = true
        }
        label.text = tag.kind == .marker ? tag.text : tag.text.capitalized
        label.sizeToFit()

        let h = Self.pillHeight
        badge.frame = CGRect(x: 4, y: 4, width: 18, height: 18)
        glyph.frame = badge.bounds.insetBy(dx: 4, dy: 4)
        number.frame = badge.bounds
        label.frame = CGRect(x: badge.frame.maxX + 6, y: (h - label.bounds.height) / 2, width: label.bounds.width, height: label.bounds.height)
        let width = label.frame.maxX + 10
        pill.frame = CGRect(x: 0, y: 0, width: width, height: h)
        stem.frame = CGRect(x: width / 2 - 0.5, y: h, width: 1, height: Self.stemHeight)
        dot.frame = CGRect(x: width / 2 - Self.dotSize / 2, y: h + Self.stemHeight - 1, width: Self.dotSize, height: Self.dotSize)
        let height = dot.frame.maxY
        frame = CGRect(x: 0, y: 0, width: width, height: height)
        // The dot sits on the route; the pill stands above it.
        centerOffset = CGPoint(x: 0, y: -(height / 2 - Self.dotSize / 2))

        let effortText = tag.effort.map { ", \($0.title.lowercased()) effort" } ?? ""
        accessibilityLabel = tag.text + effortText
        isAccessibilityElement = true
    }
}

/// Where you are now, as in the reference: a map pin in a soft circle with a dashed edge,
/// tinted with the current effort.
final class PositionAnnotationView: MKAnnotationView {
    private let halo = UIView()
    private let ring = CAShapeLayer()
    private let pin = UIImageView()
    static let size: CGFloat = 54

    var effort: Effort? {
        didSet { applyColour() }
    }

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        let size = Self.size
        frame = CGRect(x: 0, y: 0, width: size, height: size)
        backgroundColor = .clear
        halo.frame = bounds
        halo.layer.cornerRadius = size / 2
        ring.path = UIBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).cgPath
        ring.fillColor = UIColor.clear.cgColor
        ring.strokeColor = UIColor.white.withAlphaComponent(0.75).cgColor
        ring.lineWidth = 1.2
        ring.lineDashPattern = [4, 4]
        pin.image = UIImage(systemName: "mappin", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .bold))
        pin.tintColor = .white
        pin.contentMode = .center
        pin.frame = bounds
        pin.layer.shadowColor = UIColor.black.cgColor
        pin.layer.shadowOpacity = 0.4
        pin.layer.shadowRadius = 3
        pin.layer.shadowOffset = .zero
        addSubview(halo)
        layer.addSublayer(ring)
        addSubview(pin)
        displayPriority = .required
        applyColour()
        accessibilityLabel = "Your position"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func applyColour() {
        let color = UIColor.effort(effort, darkBackdrop: true)
        halo.backgroundColor = color.withAlphaComponent(0.28)
        halo.layer.shadowColor = color.cgColor
        halo.layer.shadowOpacity = 0.6
        halo.layer.shadowRadius = 10
        halo.layer.shadowOffset = .zero
    }
}

/// Which map the app shows. Satellite (3D terrain) is the default; Standard is the muted map.
nonisolated enum MapStyleSetting: String, CaseIterable, Identifiable, Sendable {
    case satellite, standard

    static let storageKey = "mapStyle"
    var id: Self { self }

    var title: String {
        switch self {
        case .satellite: "Satellite"
        case .standard: "Standard"
        }
    }

    static var current: MapStyleSetting {
        UserDefaults.standard.string(forKey: storageKey).flatMap(MapStyleSetting.init(rawValue:)) ?? .satellite
    }

    /// Whether the route is drawn for a dark backdrop: satellite imagery, or the map in dark mode.
    func darkBackdrop(dark: Bool) -> Bool { self == .satellite || dark }
}

extension View {
    /// Controls floating over the map follow the map's backdrop, not the phone's appearance:
    /// over satellite imagery (always dark) they use the dark palette, so text stays readable
    /// through the see-through surfaces. Over the standard map they follow light or dark mode.
    @ViewBuilder func overMap(_ style: MapStyleSetting) -> some View {
        if style == .satellite {
            environment(\.colorScheme, .dark)
        } else {
            self
        }
    }
}

/// Map look shared by every map in the app.
/// Satellite (default): 3D terrain imagery with a dark green wash, stronger in dark mode (Tesar).
/// Standard: the muted map, in the app's light or dark mode.
/// No places of interest. The route is a pale line with a soft glow, with mono tags for start, finish and each km or mile.
enum MapLook {
    static func apply(to map: MKMapView, dark: Bool, style: MapStyleSetting) {
        switch style {
        case .satellite:
            let configuration = MKHybridMapConfiguration(elevationStyle: .realistic)
            configuration.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = configuration
            // Light labels read best on imagery in either mode.
            map.overrideUserInterfaceStyle = .dark
        case .standard:
            let configuration = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted)
            configuration.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = configuration
            map.overrideUserInterfaceStyle = dark ? .dark : .light
        }
        map.showsCompass = false
        map.showsScale = false
    }

    /// Removes the route drawing and draws it again: wash (satellite), the route in effort colours, and markers.
    ///
    /// With recorded points (times and altitudes) every stretch is coloured by effort, and each marker
    /// takes the effort of the stretch it closes. Without them (`fallback` coordinates only) the route
    /// is drawn in the plain route colour. Returns the effort of the latest stretch.
    @discardableResult
    static func draw(
        points: [TrackPoint],
        fallback: [[CLLocationCoordinate2D]] = [],
        on map: MKMapView,
        dark: Bool,
        style: MapStyleSetting,
        units: UnitSystem,
        finished: Bool
    ) -> Effort? {
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations.filter { $0 is TagAnnotation })
        if style == .satellite {
            let world = MKMapRect.world
            var corners = [
                MKMapPoint(x: world.minX, y: world.minY), MKMapPoint(x: world.maxX, y: world.minY),
                MKMapPoint(x: world.maxX, y: world.maxY), MKMapPoint(x: world.minX, y: world.maxY),
            ]
            let dimmer = ImageryDimmer(points: &corners, count: 4)
            dimmer.title = dark ? "dark" : "light"
            map.addOverlay(dimmer, level: .aboveRoads)
        }
        let interval = units.resolved() == .imperial ? UnitSystem.metresPerMile : 1_000
        let unit = units.distanceUnit
        var tags: [TagAnnotation] = []
        var lines: [(coordinates: [CLLocationCoordinate2D], effort: Effort?)] = []
        var latest: Effort?
        let first: CLLocationCoordinate2D?
        let last: CLLocationCoordinate2D?
        let startEffort: Effort?
        let finishEffort: Effort?

        if points.count > 1 {
            let profile = EffortProfile(points: points)
            lines = profile.runs.joined().map { ($0.coordinates, $0.effort) }
            tags = profile.markers(every: interval).map {
                TagAnnotation(coordinate: $0.coordinate, kind: .marker, text: "\($0.number) \(unit)", number: $0.number, effort: $0.effort)
            }
            latest = profile.latest
            first = points.first.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            last = points.last.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            startEffort = profile.first
            finishEffort = profile.finishEffort(over: interval)
        } else {
            let segments = fallback.filter { $0.count > 1 }
            lines = segments.map { ($0, nil) }
            tags = RouteGeometry.markers(along: segments, every: interval).map {
                TagAnnotation(coordinate: $0.coordinate, kind: .marker, text: "\($0.number) \(unit)", number: $0.number)
            }
            first = segments.first?.first
            last = segments.last?.last
            startEffort = nil
            finishEffort = nil
        }

        // All halos, then glows, then cores, so one stretch's halo never covers the next stretch's line.
        for layer in [EffortLine.Layer.halo, .glow, .core] {
            for line in lines where line.coordinates.count > 1 {
                let polyline = EffortLine(coordinates: line.coordinates, count: line.coordinates.count)
                polyline.effortLevel = line.effort?.rawValue ?? -1
                polyline.layerKind = layer.rawValue
                map.addOverlay(polyline, level: .aboveRoads)
            }
        }
        if let first {
            tags.append(TagAnnotation(coordinate: first, kind: .start, text: "Start", effort: startEffort))
        }
        if finished, let last, lines.contains(where: { $0.coordinates.count > 1 }) {
            tags.append(TagAnnotation(coordinate: last, kind: .finish, text: "Finish", effort: finishEffort))
        }
        map.addAnnotations(tags)
        return latest
    }

    /// `dark` means a dark backdrop (satellite, or the map in dark mode). It is passed in, not read from the map:
    /// right after a style change the map's traits can still be the old ones.
    static func renderer(for overlay: MKOverlay, dark: Bool) -> MKOverlayRenderer {
        if let dimmer = overlay as? ImageryDimmer {
            let renderer = MKPolygonRenderer(polygon: dimmer)
            // A strong wash in dark mode; a light one in light mode, so the imagery keeps its colour.
            renderer.fillColor = UIColor(hex: 0x0B1514, alpha: dimmer.title == "dark" ? 0.5 : 0.22)
            return renderer
        }
        guard let line = overlay as? EffortLine else { return MKOverlayRenderer(overlay: overlay) }
        // A crisp bright line with a soft glow around it, like the field outline in the reference.
        let renderer = MKPolylineRenderer(polyline: line)
        renderer.lineCap = .round
        renderer.lineJoin = .round
        let color = UIColor.effort(Effort(rawValue: line.effortLevel), darkBackdrop: dark)
        switch EffortLine.Layer(rawValue: line.layerKind) ?? .core {
        case .halo:
            renderer.strokeColor = color.withAlphaComponent(dark ? 0.12 : 0.1)
            renderer.lineWidth = 14
        case .glow:
            renderer.strokeColor = color.withAlphaComponent(dark ? 0.45 : 0.32)
            renderer.lineWidth = 6.5
        case .core:
            renderer.strokeColor = color
            renderer.lineWidth = 3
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
    var style: MapStyleSetting = .satellite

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

        if coordinator.appliedDark != dark || coordinator.appliedUnits != units || coordinator.appliedStyle != style {
            coordinator.appliedDark = dark
            coordinator.appliedUnits = units
            coordinator.appliedStyle = style
            MapLook.apply(to: map, dark: dark, style: style)
            coordinator.drawnPointCount = -1
        }

        if isFollowing, map.userTrackingMode == .none, map.userLocation.location != nil {
            map.setUserTrackingMode(.followWithHeading, animated: true)
        }

        // Redraw only when the route changed. Pauses leave a gap; each stretch takes its effort colour.
        guard coordinator.drawnPointCount != points.count else { return }
        coordinator.drawnPointCount = points.count
        // Until GPS shows the user, keep the route in view.
        if map.userLocation.location == nil, points.count > 1 {
            let coords = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            let rect = MKPolyline(coordinates: coords, count: coords.count).boundingMapRect
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 160, left: 50, bottom: 300, right: 50), animated: false)
        }
        let latest = MapLook.draw(points: points, on: map, dark: dark, style: style, units: units, finished: false)
        coordinator.latestEffort = latest
        coordinator.positionView?.effort = latest
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapViewRepresentable
        var appliedDark: Bool?
        var appliedUnits: UnitSystem?
        var appliedStyle: MapStyleSetting?
        private var centeredOnce = false
        var drawnPointCount = -1
        var latestEffort: Effort?
        weak var positionView: PositionAnnotationView?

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
            MapLook.renderer(for: overlay, dark: (appliedStyle ?? .satellite).darkBackdrop(dark: appliedDark ?? false))
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation {
                let id = "position"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id) as? PositionAnnotationView
                    ?? PositionAnnotationView(annotation: annotation, reuseIdentifier: id)
                view.annotation = annotation
                view.effort = latestEffort
                positionView = view
                return view
            }
            return MapLook.view(for: annotation, in: mapView)
        }
    }
}
