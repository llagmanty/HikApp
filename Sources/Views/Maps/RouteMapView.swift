import SwiftUI
import MapKit

/// Static, non-interactive map used in the post-hike summary.
struct RouteMapView: UIViewRepresentable {
    let coordinates: [CLLocationCoordinate2D]
    /// Drawn as separate lines, so pauses leave a gap. Defaults to one line through `coordinates`.
    var segments: [[CLLocationCoordinate2D]]? = nil

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.isUserInteractionEnabled = false
        map.mapType = .mutedStandard
        map.isPitchEnabled = false
        map.showsBuildings = true
        map.delegate = context.coordinator
        map.pointOfInterestFilter = .includingAll
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        map.removeAnnotations(map.annotations)
        map.removeOverlays(map.overlays)
        guard !coordinates.isEmpty else { return }

        if coordinates.count > 1 {
            let polyline = MKPolyline(coordinates: coordinates, count: coordinates.count)
            for line in segments ?? [coordinates] where line.count > 1 {
                map.addOverlay(MKPolyline(coordinates: line, count: line.count))
            }
            context.coordinator.frame(polyline.boundingMapRect, in: map)
        } else if let only = coordinates.first {
            map.setCenter(only, animated: false)
        }

        addPin(to: map, coordinate: coordinates.first!, title: "Start", isStart: true)
        if coordinates.count > 1 {
            addPin(to: map, coordinate: coordinates.last!, title: "Finish", isStart: false)
        }
    }

    private func addPin(to map: MKMapView, coordinate: CLLocationCoordinate2D, title: String, isStart: Bool) {
        let pin = MKPointAnnotation()
        pin.coordinate = coordinate
        pin.title = title
        map.addAnnotation(pin)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        /// Fits the route and tilts the camera. A map that has not been laid out yet (for example
        /// in a screen that is just being presented) has no size, so it waits for one.
        func frame(_ rect: MKMapRect, in map: MKMapView, attempt: Int = 0) {
            guard map.bounds.width > 1, map.bounds.height > 1 else {
                guard attempt < 40 else { return }
                Task { @MainActor [weak self, weak map] in
                    try? await Task.sleep(for: .milliseconds(50))
                    guard let self, let map else { return }
                    self.frame(rect, in: map, attempt: attempt + 1)
                }
                return
            }
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 48, left: 32, bottom: 48, right: 32), animated: false)
            // Tilt the overview to 3D once the region is set.
            let camera = MKMapCamera(
                lookingAtCenter: map.region.center,
                fromDistance: map.camera.altitude,
                pitch: 45,
                heading: map.camera.heading
            )
            map.setCamera(camera, animated: false)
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

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard !(annotation is MKUserLocation) else { return nil }
            let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
            let isStart = annotation.title == "Start"
            view.markerTintColor = isStart ? .systemGreen : .systemRed
            view.glyphImage = UIImage(systemName: isStart ? "flag.fill" : "flag.checkered")
            view.displayPriority = .required
            return view
        }
    }
}
