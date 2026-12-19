import CoreLocation
import Combine
import Foundation

/// Location permission and the current position for the home screen (map and weather).
/// Recording a session is done by `SessionRecorder`.
@MainActor
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let clManager = CLLocationManager()

    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var currentLocation: CLLocation?

    override init() {
        super.init()
        clManager.delegate = self
        clManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = clManager.authorizationStatus
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    func requestPermission() {
        clManager.requestWhenInUseAuthorization()
    }

    /// Asks once for the current position (for the home map and the weather chip).
    func refreshLocation() {
        guard isAuthorized else { return }
        clManager.requestLocation()
    }

    // MARK: - CLLocationManagerDelegate
    // Core Location calls these on the thread that created the manager (the main thread).

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last, loc.horizontalAccuracy >= 0 else { return }
        MainActor.assumeIsolated {
            currentLocation = loc
            // For the start screen's landmark next time; rounded to about 1 km, kept on this phone.
            Landmark.rememberLastPlace(loc)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // No position yet (for example no GPS indoors); the home map keeps its default view.
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            authorizationStatus = status
            refreshLocation()
        }
    }
}
