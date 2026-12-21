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

/// Where you are now, as a navigation arrow: an arrowhead in the current effort colour with a
/// porcelain edge and a soft glow, pointing the way you're moving, over a slowly pulsing halo.
final class NavigationArrowView: MKAnnotationView {
    private let halo = CALayer()
    private let pulse = CALayer()
    private let arrow = CAShapeLayer()
    static let size: CGFloat = 64

    var effort: Effort? {
        didSet { applyColour() }
    }

    /// Radians clockwise from the top of the screen.
    var angle: CGFloat = 0 {
        didSet {
            guard abs(angle - oldValue) > 0.001 else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.25)
            arrow.setAffineTransform(CGAffineTransform(rotationAngle: angle))
            CATransaction.commit()
        }
    }

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        let size = Self.size
        frame = CGRect(x: 0, y: 0, width: size, height: size)
        backgroundColor = .clear

        pulse.frame = bounds
        pulse.cornerRadius = size / 2
        halo.frame = bounds.insetBy(dx: 12, dy: 12)
        halo.cornerRadius = halo.bounds.width / 2

        // Tip at the top, two wings and a notch, like the reference's arrow.
        let a = CGRect(x: 0, y: 0, width: 30, height: 34)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: a.midX, y: 1))
        path.addLine(to: CGPoint(x: a.maxX - 2, y: a.maxY - 2))
        path.addLine(to: CGPoint(x: a.midX, y: a.maxY - 9))
        path.addLine(to: CGPoint(x: 2, y: a.maxY - 2))
        path.close()
        arrow.bounds = a
        arrow.position = CGPoint(x: size / 2, y: size / 2)
        arrow.path = path.cgPath
        arrow.lineJoin = .round
        arrow.lineWidth = 2.5
        arrow.strokeColor = UIColor(hex: 0xEDEED7).cgColor
        arrow.shadowOpacity = 0.9
        arrow.shadowRadius = 8
        arrow.shadowOffset = .zero

        layer.addSublayer(pulse)
        layer.addSublayer(halo)
        layer.addSublayer(arrow)
        displayPriority = .required
        accessibilityLabel = "Your position"
        applyColour()
        startPulse()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func applyColour() {
        let color = UIColor.effort(effort, darkBackdrop: true)
        pulse.backgroundColor = color.withAlphaComponent(0.35).cgColor
        halo.backgroundColor = color.withAlphaComponent(0.22).cgColor
        arrow.fillColor = color.cgColor
        arrow.shadowColor = color.cgColor
    }

    private func startPulse() {
        guard !UIAccessibility.isReduceMotionEnabled else {
            pulse.opacity = 0
            return
        }
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.55
        scale.toValue = 1.0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 1.8
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        pulse.add(group, forKey: "pulse")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        startPulse()
    }
}

#if DEBUG && targetEnvironment(simulator)
/// The replayed position in the moving-map demo (the simulator has no real walk to follow).
nonisolated final class ReplayAnnotation: MKPointAnnotation {}
#endif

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
    /// `pointsOfInterest` is none everywhere except the Home map, which shows trails and parks.
    static func apply(to map: MKMapView, dark: Bool, style: MapStyleSetting,
                      pointsOfInterest: MKPointOfInterestFilter = .excludingAll) {
        switch style {
        case .satellite:
            let configuration = MKHybridMapConfiguration(elevationStyle: .realistic)
            configuration.pointOfInterestFilter = pointsOfInterest
            map.preferredConfiguration = configuration
            // Light labels read best on imagery in either mode.
            map.overrideUserInterfaceStyle = .dark
        case .standard:
            let configuration = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted)
            configuration.pointOfInterestFilter = pointsOfInterest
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
    /// False while the app is in the background (screen locked): the route is redrawn on return.
    var drawsRoute = true

    /// Redrawing the route replaces every line and marker, so it is done at most this often.
    static let minimumRedrawInterval: TimeInterval = 4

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

        var replaying = false
        #if DEBUG && targetEnvironment(simulator)
        if let replay = TourDriver.shared.replayLocation {
            replaying = true
            showReplay(replay, course: TourDriver.shared.replayCourse, on: map, coordinator: coordinator)
        }
        #endif

        // Redraw only when the route changed, and not more often than every few seconds (each new point
        // would otherwise replace every line on the map). The first draw and a change of look are immediate.
        guard drawsRoute, coordinator.drawnPointCount != points.count else { return }
        let wait = coordinator.lastRouteDraw.map { Self.minimumRedrawInterval - Date().timeIntervalSince($0) } ?? 0
        if !replaying, coordinator.drawnPointCount > 1, wait > 0 {
            coordinator.scheduleRouteDraw(on: map, after: wait)
            return
        }
        coordinator.drawRoute(on: map, replaying: replaying)
    }

    #if DEBUG && targetEnvironment(simulator)
    /// The moving-map demo: an arrow at the replayed position, and the camera following it
    /// heading-up, as during a real walk.
    private func showReplay(_ location: CLLocation, course: CLLocationDirection, on map: MKMapView, coordinator: Coordinator) {
        map.showsUserLocation = false
        let annotation: ReplayAnnotation
        if let existing = coordinator.replayAnnotation {
            annotation = existing
        } else {
            annotation = ReplayAnnotation()
            coordinator.replayAnnotation = annotation
            map.addAnnotation(annotation)
        }
        annotation.coordinate = location.coordinate
        let camera = MKMapCamera(lookingAtCenter: location.coordinate, fromDistance: 520, pitch: 55, heading: course)
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveLinear, .beginFromCurrentState]) {
            map.camera = camera
        }
        coordinator.positionView?.angle = 0
    }
    #endif

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapViewRepresentable
        var appliedDark: Bool?
        var appliedUnits: UnitSystem?
        var appliedStyle: MapStyleSetting?
        private var centeredOnce = false
        var drawnPointCount = -1
        var lastRouteDraw: Date?
        private var pendingRouteDraw = false
        var latestEffort: Effort?
        weak var positionView: NavigationArrowView?
        #if DEBUG && targetEnvironment(simulator)
        var replayAnnotation: ReplayAnnotation?
        #endif

        init(parent: MapViewRepresentable) {
            self.parent = parent
        }

        /// Draws the route as it is now. Pauses leave a gap; each stretch takes its effort colour.
        func drawRoute(on map: MKMapView, replaying: Bool) {
            let points = parent.points
            drawnPointCount = points.count
            lastRouteDraw = .now
            // Until GPS shows the user, keep the route in view.
            if !replaying, map.userLocation.location == nil, points.count > 1 {
                let coords = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                let rect = MKPolyline(coordinates: coords, count: coords.count).boundingMapRect
                map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 160, left: 50, bottom: 300, right: 50), animated: false)
            }
            let latest = MapLook.draw(points: points, on: map, dark: appliedDark ?? true, style: parent.style,
                                      units: parent.units, finished: false)
            latestEffort = latest
            positionView?.effort = latest
            updateArrow(in: map)
        }

        /// Draws once the interval has passed, with the newest points, so the last stretch is never left off.
        func scheduleRouteDraw(on map: MKMapView, after delay: TimeInterval) {
            guard !pendingRouteDraw else { return }
            pendingRouteDraw = true
            Task { @MainActor [weak self, weak map] in
                try? await Task.sleep(for: .seconds(delay))
                guard let self, let map else { return }
                self.pendingRouteDraw = false
                guard self.parent.drawsRoute, self.drawnPointCount != self.parent.points.count else { return }
                self.drawRoute(on: map, replaying: false)
            }
        }

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            updateArrow(in: mapView)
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

        /// Points the arrow the way you're moving: the GPS course, or the direction of the last stretch
        /// of the route, against the way the map is turned.
        func updateArrow(in map: MKMapView) {
            guard let view = positionView else { return }
            var course: CLLocationDirection?
            if let location = map.userLocation.location, location.course >= 0, location.speed > 0.3 {
                course = location.course
            }
            #if DEBUG && targetEnvironment(simulator)
            if replayAnnotation != nil { course = nil }
            #endif
            if course == nil, parent.points.count > 1 {
                let a = parent.points[parent.points.count - 2], b = parent.points[parent.points.count - 1]
                course = RouteGeometry.bearing(
                    from: CLLocationCoordinate2D(latitude: a.latitude, longitude: a.longitude),
                    to: CLLocationCoordinate2D(latitude: b.latitude, longitude: b.longitude))
            }
            guard let course else { return }
            view.angle = CGFloat((course - map.camera.heading) * .pi / 180)
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            updateArrow(in: mapView)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            MapLook.renderer(for: overlay, dark: (appliedStyle ?? .satellite).darkBackdrop(dark: appliedDark ?? false))
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            var isPosition = annotation is MKUserLocation
            #if DEBUG && targetEnvironment(simulator)
            isPosition = isPosition || annotation is ReplayAnnotation
            #endif
            if isPosition {
                let id = "position"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id) as? NavigationArrowView
                    ?? NavigationArrowView(annotation: annotation, reuseIdentifier: id)
                view.annotation = annotation
                view.effort = latestEffort
                positionView = view
                updateArrow(in: mapView)
                return view
            }
            return MapLook.view(for: annotation, in: mapView)
        }
    }
}
