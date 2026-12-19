import SwiftUI
import MapKit
import CoreLocation

/// The soft, wide line drawn under the route to make it glow.
nonisolated final class RouteGlow: MKPolyline {}

/// Map look shared by every map in the app: muted colours, no places of interest,
/// and the route as a glowing accent line.
enum MapLook {
    static func apply(to map: MKMapView) {
        let configuration = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted)
        configuration.pointOfInterestFilter = .excludingAll
        configuration.showsTraffic = false
        map.preferredConfiguration = configuration
        map.showsCompass = false
        map.showsScale = false
    }

    /// Adds one route line with its glow underneath.
    static func addRoute(_ coordinates: [CLLocationCoordinate2D], to map: MKMapView) {
        guard coordinates.count > 1 else { return }
        map.addOverlay(RouteGlow(coordinates: coordinates, count: coordinates.count), level: .aboveRoads)
        map.addOverlay(MKPolyline(coordinates: coordinates, count: coordinates.count), level: .aboveRoads)
    }

    static func renderer(for overlay: MKOverlay) -> MKOverlayRenderer {
        guard let polyline = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
        let renderer = MKPolylineRenderer(polyline: polyline)
        renderer.lineCap = .round
        renderer.lineJoin = .round
        if polyline is RouteGlow {
            renderer.strokeColor = UIColor.appAccent.withAlphaComponent(0.28)
            renderer.lineWidth = 16
        } else {
            renderer.strokeColor = .appAccent
            renderer.lineWidth = 5
        }
        return renderer
    }
}

/// Live map during a session. Follows the user until they move the map; `isFollowing` turns
/// false then, and setting it back to true re-centres.
struct MapViewRepresentable: UIViewRepresentable {
    let points: [TrackPoint]
    let currentLocation: CLLocation?
    @Binding var isFollowing: Bool

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        MapLook.apply(to: map)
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
        context.coordinator.parent = self

        if isFollowing, map.userTrackingMode == .none, map.userLocation.location != nil {
            map.setUserTrackingMode(.followWithHeading, animated: true)
        }

        // Redraw only when the route changed. One line per segment, so pauses leave a gap.
        guard context.coordinator.drawnPointCount != points.count else { return }
        context.coordinator.drawnPointCount = points.count
        map.removeOverlays(map.overlays)
        // Until GPS shows the user, keep the route in view.
        if map.userLocation.location == nil, points.count > 1 {
            let coords = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            let rect = MKPolyline(coordinates: coords, count: coords.count).boundingMapRect
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 160, left: 50, bottom: 260, right: 50), animated: false)
        }
        for segment in Dictionary(grouping: points, by: \.segment).sorted(by: { $0.key < $1.key }).map(\.value) {
            MapLook.addRoute(segment.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }, to: map)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapViewRepresentable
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
            MapLook.renderer(for: overlay)
        }
    }
}
