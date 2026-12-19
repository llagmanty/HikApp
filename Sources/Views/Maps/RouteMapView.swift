import SwiftUI
import MapKit

/// Static, non-interactive map of a finished route, used on the summary and in history.
/// Tags for start, finish and each km or mile, a scale, and the start coordinates in mono type.
struct RouteMapView: UIViewRepresentable {
    let coordinates: [CLLocationCoordinate2D]
    /// Drawn as separate lines, so pauses leave a gap. Defaults to one line through `coordinates`.
    var segments: [[CLLocationCoordinate2D]]? = nil
    var units: UnitSystem = .automatic
    var style: MapStyleSetting = .satellite

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.isUserInteractionEnabled = false
        map.isPitchEnabled = false
        map.delegate = context.coordinator

        let scale = MKScaleView(mapView: map)
        scale.scaleVisibility = .visible
        scale.legendAlignment = .trailing
        scale.translatesAutoresizingMaskIntoConstraints = false
        map.addSubview(scale)
        NSLayoutConstraint.activate([
            scale.trailingAnchor.constraint(equalTo: map.trailingAnchor, constant: -14),
            scale.bottomAnchor.constraint(equalTo: map.bottomAnchor, constant: -12),
        ])
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let dark = context.environment.colorScheme == .dark
        let key = "\(dark)-\(units.rawValue)-\(style.rawValue)-\(coordinates.count)"
        guard context.coordinator.drawnKey != key else { return }
        context.coordinator.drawnKey = key
        context.coordinator.backdropDark = style.darkBackdrop(dark: dark)
        MapLook.apply(to: map, dark: dark, style: style)
        guard !coordinates.isEmpty else { return }

        MapLook.draw(segments ?? [coordinates], on: map, dark: dark, style: style, units: units, finished: true)
        if coordinates.count > 1 {
            let polyline = MKPolyline(coordinates: coordinates, count: coordinates.count)
            context.coordinator.frame(polyline.boundingMapRect, in: map)
        } else if let only = coordinates.first {
            map.setCenter(only, animated: false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var drawnKey: String?
        var backdropDark = true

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
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 56, left: 40, bottom: 48, right: 40), animated: false)
            // Tilt the overview to 3D once the region is set.
            let camera = MKMapCamera(
                lookingAtCenter: map.region.center,
                fromDistance: map.camera.altitude,
                pitch: 40,
                heading: map.camera.heading
            )
            map.setCamera(camera, animated: false)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            MapLook.renderer(for: overlay, dark: backdropDark)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            MapLook.view(for: annotation, in: mapView)
        }
    }
}

/// The route map in a card, with the start coordinates in the corner.
struct RouteMapCard: View {
    let coordinates: [CLLocationCoordinate2D]
    var segments: [[CLLocationCoordinate2D]]?
    var units: UnitSystem
    var height: CGFloat = 300
    @AppStorage(MapStyleSetting.storageKey) private var style: MapStyleSetting = .satellite

    var body: some View {
        RouteMapView(coordinates: coordinates, segments: segments, units: units, style: style)
            .frame(height: height)
            .overlay(alignment: .topLeading) {
                if let start = coordinates.first {
                    Text(String(format: "%.4f, %.4f", start.latitude, start.longitude))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(UIColor.tagText))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(UIColor.tagBackground), in: RoundedRectangle(cornerRadius: 4))
                        .padding(12)
                        .accessibilityLabel("Start coordinates")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Route map")
    }
}
