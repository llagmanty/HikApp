import SwiftUI
import MapKit
import CoreLocation

struct MapViewRepresentable: UIViewRepresentable {
    let points: [TrackPoint]
    let currentLocation: CLLocation?
    @Binding var isFollowing: Bool

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.mapType = .mutedStandard
        map.showsUserLocation = true
        map.showsBuildings = true
        map.showsCompass = false   // hide the default top-right compass
        map.isPitchEnabled = true
        map.pointOfInterestFilter = .includingAll
        map.userTrackingMode = .followWithHeading

        // Custom compass pinned to the top-right corner, below the status banner
        let compass = MKCompassButton(mapView: map)
        compass.compassVisibility = .visible
        compass.translatesAutoresizingMaskIntoConstraints = false
        map.addSubview(compass)
        NSLayoutConstraint.activate([
            compass.trailingAnchor.constraint(equalTo: map.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            compass.topAnchor.constraint(equalTo: map.safeAreaLayoutGuide.topAnchor, constant: 110)
        ])

        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        // Redraw only when the route changed. One line per segment, so pauses leave a gap.
        guard context.coordinator.drawnPointCount != points.count else { return }
        context.coordinator.drawnPointCount = points.count
        map.removeOverlays(map.overlays)
        // Until GPS shows the user, keep the route in view.
        if map.userLocation.location == nil, points.count > 1 {
            let coords = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            let rect = MKPolyline(coordinates: coords, count: coords.count).boundingMapRect
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 160, left: 50, bottom: 320, right: 50), animated: false)
        }
        for segment in Dictionary(grouping: points, by: \.segment).values where segment.count > 1 {
            let coords = segment.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            map.addOverlay(MKPolyline(coordinates: coords, count: coords.count))
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        private var centeredOnce = false
        var drawnPointCount = -1

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard !centeredOnce, let loc = userLocation.location else { return }
            centeredOnce = true
            // Apply 3D camera on first real location fix
            let cam = MKMapCamera(
                lookingAtCenter: loc.coordinate,
                fromDistance: 400,
                pitch: 45,
                heading: mapView.camera.heading
            )
            mapView.setCamera(cam, animated: true)
            mapView.setUserTrackingMode(.followWithHeading, animated: false)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let polyline = overlay as? MKPolyline else {
                return MKOverlayRenderer(overlay: overlay)
            }
            let r = MKPolylineRenderer(polyline: polyline)
            r.strokeColor = .systemGreen
            r.lineWidth = 5
            r.lineCap = .round
            r.lineJoin = .round
            return r
        }
    }
}
