import SwiftUI
import MapKit
import CoreLocation

/// Non-interactive map behind Home: dimmed satellite terrain in dark mode, the muted map in light mode,
/// tilted over the user's location.
struct HomeMapBackground: UIViewRepresentable {
    let coordinate: CLLocationCoordinate2D?
    var style: MapStyleSetting = .satellite

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.isUserInteractionEnabled = false
        map.setCamera(camera(for: coordinate), animated: false)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let dark = context.environment.colorScheme == .dark
        if context.coordinator.appliedDark != dark || context.coordinator.appliedStyle != style {
            context.coordinator.appliedDark = dark
            context.coordinator.appliedStyle = style
            MapLook.apply(to: map, dark: dark, style: style)
            MapLook.draw(points: [], on: map, dark: dark, style: style, units: .automatic, finished: false)
        }
        guard let coord = coordinate else { return }
        map.setCamera(camera(for: coord), animated: true)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var appliedDark: Bool?
        var appliedStyle: MapStyleSetting?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            MapLook.renderer(for: overlay, dark: (appliedStyle ?? .satellite).darkBackdrop(dark: appliedDark ?? false))
        }
    }

    private func camera(for coord: CLLocationCoordinate2D?) -> MKMapCamera {
        MKMapCamera(
            lookingAtCenter: coord ?? CLLocationCoordinate2D(latitude: 43.6465, longitude: -79.4637),
            fromDistance: 2_200,
            pitch: 58,
            heading: 20
        )
    }
}
