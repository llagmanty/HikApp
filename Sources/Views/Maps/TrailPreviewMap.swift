import MapKit
import SwiftUI

/// A trail's route on satellite imagery, framed to fit, in effort colours where the effort is known.
/// Used in a trail's details before and after it's downloaded. You can pinch and drag it; it doesn't tilt.
struct TrailPreviewMap: UIViewRepresentable {
    let runs: [TrailRun]

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        map.showsUserLocation = false
        MapLook.apply(to: map, dark: true, style: .satellite)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let key = runs.map { "\($0.effort?.rawValue ?? -1):\($0.coordinates.count)" }.joined(separator: ",")
        guard context.coordinator.drawn != key else { return }
        context.coordinator.drawn = key
        map.removeOverlays(map.overlays)
        SavedTrailLine.add(runs, to: map)
        let rect = runs.reduce(MKMapRect.null) { rect, run in
            rect.union(MKPolyline(coordinates: run.coordinates, count: run.coordinates.count).boundingMapRect)
        }
        if !rect.isNull {
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 28, left: 28, bottom: 28, right: 28), animated: false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var drawn: String?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let line = overlay as? SavedTrailLine { return line.renderer(darkBackdrop: true) }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
