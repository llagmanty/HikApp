import SwiftUI
import MapKit
import CoreLocation

/// The map behind Home: dimmed satellite terrain in dark mode, the muted map in light mode, tilted
/// over the user's location. It can be explored like Maps: drag to move, pinch to zoom, two fingers to
/// turn it or (dragging up and down) to tilt the 3D view. While it follows you it stays centred on
/// your location; once you move it, it stays where you left it until `isFollowing` is set again,
/// which flies back to the starting 3D view over your location.
///
/// Trails, parks and national parks from Apple Maps show on the map; tapping one gives its map item
/// (for Apple's place card). `focus` flies the map to a place picked from the Nearby list.
struct HomeMapBackground: UIViewRepresentable {
    let coordinate: CLLocationCoordinate2D?
    var style: MapStyleSetting = .satellite
    @Binding var isFollowing: Bool
    var focus: MKMapItem?
    /// Trails downloaded from open data, drawn as thin glowing lines.
    var savedTrails: [SavedTrail] = []
    /// A downloaded trail to fly to and fit on screen.
    var focusTrail: SavedTrail?
    /// Rain and snow for the next 12 hours, animated over the map (nil: none).
    var precipitation: PrecipitationForecast?
    /// False while Home is covered (a session, the hub, a sheet) or the app isn't active: the
    /// animation stops, so it doesn't redraw the map where nobody sees it.
    var precipitationPlays = true
    /// The hour the animation is showing, for the label on Home.
    var onPrecipitationHour: (Int) -> Void = { _ in }
    var onSelect: (MKMapItem?) -> Void = { _ in }

    /// The Apple Maps places shown on Home: what someone choosing a hike looks for.
    static let trailPlaces = MKPointOfInterestFilter(including: [.hiking, .nationalPark, .park])

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.isZoomEnabled = true
        map.isScrollEnabled = true
        map.isRotateEnabled = true
        map.isPitchEnabled = true
        // Close enough to see the trail at your feet, far enough to see the whole region.
        map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 150,
                                                        maxCenterCoordinateDistance: 400_000)
        map.showsCompass = false
        // Trails and parks on the map can be tapped for their details.
        map.selectableMapFeatures = [.pointsOfInterest]
        map.setCamera(Self.camera(for: coordinate), animated: false)

        // The compass on the right, below the weather: once you've moved the map and turned it away
        // from north; a tap turns it back. Hidden while following, where the view is always the same.
        let compass = MKCompassButton(mapView: map)
        compass.compassVisibility = .hidden
        context.coordinator.compass = compass
        compass.translatesAutoresizingMaskIntoConstraints = false
        map.addSubview(compass)
        NSLayoutConstraint.activate([
            compass.trailingAnchor.constraint(equalTo: map.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            compass.topAnchor.constraint(equalTo: map.safeAreaLayoutGuide.topAnchor, constant: 56),
        ])
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        let dark = context.environment.colorScheme == .dark
        if coordinator.appliedDark != dark || coordinator.appliedStyle != style {
            coordinator.appliedDark = dark
            coordinator.appliedStyle = style
            MapLook.apply(to: map, dark: dark, style: style, pointsOfInterest: Self.trailPlaces)
            MapLook.draw(points: [], on: map, dark: dark, style: style, units: .automatic, finished: false)
            coordinator.drawnTrails = nil  // drawing the look clears every overlay
            coordinator.precipitation = nil
        }
        coordinator.animator.onHour = onPrecipitationHour
        if coordinator.precipitation?.loadedAt != precipitation?.loadedAt {
            if let old = coordinator.precipitation { map.removeOverlay(old) }
            coordinator.animator.pause()
            coordinator.precipitation = nil
            if let precipitation, precipitation.hasPrecipitation {
                let overlay = PrecipitationOverlay(forecast: precipitation, opacity: 0.6)
                coordinator.precipitation = overlay
                coordinator.animator.overlay = overlay
                map.addOverlay(overlay, level: .aboveRoads)
                coordinator.drawnTrails = nil  // trails go back on top of it
                coordinator.animator.progress = 0
            } else {
                coordinator.animator.overlay = nil
            }
        }
        if precipitationPlays, !UIAccessibility.isReduceMotionEnabled {
            coordinator.animator.play()
        } else {
            coordinator.animator.pause()
        }
        let trailIDs = savedTrails.map(\.id)
        if coordinator.drawnTrails != trailIDs {
            coordinator.drawnTrails = trailIDs
            map.removeOverlays(map.overlays.filter { $0 is SavedTrailLine })
            SavedTrailLine.add(savedTrails.flatMap(\.effortRuns), to: map)
        }
        coordinator.compass?.compassVisibility = isFollowing ? .hidden : .adaptive
        // A place picked from the Nearby list: fly there, tilted, a little closer than the start view.
        if let focus, focus != coordinator.focused {
            coordinator.focused = focus
            let camera = MKMapCamera(lookingAtCenter: focus.location.coordinate, fromDistance: 1_600,
                                     pitch: 55, heading: map.camera.heading)
            map.setCamera(camera, animated: true)
            return
        }
        if focus == nil { coordinator.focused = nil }
        // A downloaded trail: fit the whole route on screen, seen from above at a slight tilt.
        if let focusTrail, focusTrail.id != coordinator.focusedTrail {
            coordinator.focusedTrail = focusTrail.id
            let rect = focusTrail.coordinateLines.reduce(MKMapRect.null) { rect, line in
                rect.union(MKPolyline(coordinates: line, count: line.count).boundingMapRect)
            }
            if !rect.isNull {
                map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 140, left: 60, bottom: 260, right: 60),
                                      animated: true)
            }
            return
        }
        if focusTrail == nil { coordinator.focusedTrail = nil }
        // Follows you only until you move the map; Re-centre flies back (to the starting view over
        // Toronto when your location isn't known yet).
        guard isFollowing else { return }
        let coord = coordinate ?? map.userLocation.location?.coordinate
        let moved = coord.map { map.camera.centerCoordinate.distance(to: $0) > 5 } ?? false
        if moved || !coordinator.wasFollowing {
            map.setCamera(Self.camera(for: coord), animated: true)
        }
        coordinator.wasFollowing = true
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: HomeMapBackground
        var appliedDark: Bool?
        var appliedStyle: MapStyleSetting?
        var wasFollowing = true
        weak var compass: MKCompassButton?
        var focused: MKMapItem?
        var focusedTrail: String?
        var drawnTrails: [String]?
        var precipitation: PrecipitationOverlay?
        let animator = PrecipitationAnimator()

        init(parent: HomeMapBackground) {
            self.parent = parent
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let darkBackdrop = (appliedStyle ?? .satellite).darkBackdrop(dark: appliedDark ?? false)
            if let line = overlay as? SavedTrailLine {
                return line.renderer(darkBackdrop: darkBackdrop)
            }
            if overlay is PrecipitationOverlay {
                let renderer = PrecipitationRenderer(overlay: overlay)
                animator.renderer = renderer
                return renderer
            }
            return MapLook.renderer(for: overlay, dark: (appliedStyle ?? .satellite).darkBackdrop(dark: appliedDark ?? false))
        }

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            // A pan, pinch, turn or tilt by the user: stop following.
            guard Self.userIsTouching(mapView) else { return }
            wasFollowing = false
            Task { @MainActor [weak self] in
                guard let self, self.parent.isFollowing else { return }
                self.parent.isFollowing = false
            }
        }

        /// A trail or park tapped on the map: look up its details for Apple's place card.
        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            guard let feature = annotation as? MKMapFeatureAnnotation else { return }
            Task { @MainActor [weak self] in
                let item = try? await MKMapItemRequest(mapFeatureAnnotation: feature).mapItem
                self?.parent.onSelect(item)
                mapView.deselectAnnotation(annotation, animated: true)
            }
        }

        /// MKMapView has no "moved by the user" callback; its own gesture recognizers say so.
        static func userIsTouching(_ map: MKMapView) -> Bool {
            let recognizers = (map.subviews.first?.gestureRecognizers ?? []) + (map.gestureRecognizers ?? [])
            return recognizers.contains { $0.state == .began || $0.state == .changed }
        }
    }

    /// The starting view: 3D, tilted, a little turned, about 2 km from your location.
    static func camera(for coord: CLLocationCoordinate2D?) -> MKMapCamera {
        MKMapCamera(
            lookingAtCenter: coord ?? CLLocationCoordinate2D(latitude: 43.6465, longitude: -79.4637),
            fromDistance: 2_200,
            pitch: 58,
            heading: 20
        )
    }
}

private extension CLLocationCoordinate2D {
    func distance(to other: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}

/// One layer of a trail's line (downloaded on Home, or previewed in a trail's details): a wide halo,
/// a glow, or the thin bright core, in an effort colour or, when the effort isn't known, lime.
nonisolated final class SavedTrailLine: MKPolyline {
    enum Layer: CaseIterable { case halo, glow, core }
    var layer: Layer = .core
    /// `Effort` raw value, or -1 when the effort isn't known.
    var effortLevel = -1

    /// Adds every run, all halos first, then glows, then cores, so cores are never covered.
    @MainActor static func add(_ runs: [TrailRun], to map: MKMapView) {
        for layer in Layer.allCases {
            for run in runs where run.coordinates.count > 1 {
                let overlay = SavedTrailLine(coordinates: run.coordinates, count: run.coordinates.count)
                overlay.layer = layer
                overlay.effortLevel = run.effort?.rawValue ?? -1
                map.addOverlay(overlay, level: .aboveRoads)
            }
        }
    }

    /// A thin, bright line with a soft glow, like a field outline on satellite imagery. Fixed
    /// colours: MapKit draws lines off the main thread, where a dynamic colour's provider must not run.
    @MainActor func renderer(darkBackdrop: Bool) -> MKPolylineRenderer {
        let renderer = MKPolylineRenderer(polyline: self)
        renderer.lineCap = .round
        renderer.lineJoin = .round
        let effort = Effort(rawValue: effortLevel)
        let glow = effort.map { UIColor.effort($0, darkBackdrop: darkBackdrop) }
            ?? (darkBackdrop ? UIColor(hex: 0xC8F27C) : UIColor(hex: 0x4F8A2A))
        switch layer {
        case .halo:
            renderer.strokeColor = glow.withAlphaComponent(darkBackdrop ? 0.12 : 0.1)
            renderer.lineWidth = 3.5
        case .glow:
            renderer.strokeColor = glow.withAlphaComponent(darkBackdrop ? 0.42 : 0.32)
            renderer.lineWidth = 1.75
        case .core:
            // Unknown effort: near-white lime core; an effort: the effort colour itself.
            renderer.strokeColor = effort == nil
                ? (darkBackdrop ? UIColor(hex: 0xF1FFD6) : UIColor(hex: 0x3B6E1E))
                : glow
            renderer.lineWidth = effort == nil ? 0.75 : 1.25
        }
        return renderer
    }
}
