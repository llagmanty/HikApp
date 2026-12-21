import MapKit
import Synchronization
import SwiftUI

/// The precipitation forecast as a map overlay: one image per hour, cross-faded so the animation
/// moves smoothly from hour to hour. `progress` is the hour being shown (2.5 = halfway from the
/// third hour to the fourth); it's read while MapKit draws on its own threads, hence the lock.
nonisolated final class PrecipitationOverlay: NSObject, MKOverlay {
    let coordinate: CLLocationCoordinate2D
    let boundingMapRect: MKMapRect
    let images: [CGImage]
    let loadedAt: Date
    /// Lighter on Home, where it sits under everything else; fuller on its own map.
    let opacity: Double
    private let state = Mutex(0.0)

    init(forecast: PrecipitationForecast, opacity: Double = 1) {
        self.opacity = opacity
        let bounds = forecast.bounds
        let a = MKMapPoint(bounds.southWest), b = MKMapPoint(bounds.northEast)
        boundingMapRect = MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        coordinate = forecast.center
        images = forecast.images
        loadedAt = forecast.loadedAt
    }

    var progress: Double {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
}

nonisolated final class PrecipitationRenderer: MKOverlayRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let overlay = overlay as? PrecipitationOverlay, !overlay.images.isEmpty else { return }
        let count = overlay.images.count
        let progress = max(0, overlay.progress)
        let index = Int(progress) % count
        let next = min(index + 1, count - 1)
        let fraction = progress - floor(progress)
        let rect = self.rect(for: overlay.boundingMapRect)
        context.interpolationQuality = .high
        // MapKit's context runs top to bottom; images run bottom to top.
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        let frame = CGRect(origin: .zero, size: rect.size)
        context.setAlpha((1 - fraction) * overlay.opacity)
        context.draw(overlay.images[index], in: frame)
        if fraction > 0, next != index {
            context.setAlpha(fraction * overlay.opacity)
            context.draw(overlay.images[next], in: frame)
        }
    }
}

/// Plays the forecast: about a second per hour, a pause on the last hour, then again from now.
/// Moves the overlay's hour and redraws it, and reports each new hour for the time label.
@MainActor
final class PrecipitationAnimator {
    static let secondsPerHour = 0.9
    static let holdAtEnd = 1.6

    weak var renderer: PrecipitationRenderer?
    var overlay: PrecipitationOverlay?
    var onHour: (Int) -> Void = { _ in }
    private(set) var isPlaying = false
    private var timer: Timer?
    private var hold = 0.0
    private var lastHour = -1

    var progress: Double {
        get { overlay?.progress ?? 0 }
        set {
            overlay?.progress = newValue
            renderer?.setNeedsDisplay()
            let hour = Int(newValue)
            if hour != lastHour {
                lastHour = hour
                onHour(hour)
            }
        }
    }

    /// Redraws a second. The cross-fade between hours stays smooth at this rate, and each redraw
    /// repaints the overlay's map tiles, so fewer is kinder to the battery.
    static let framesPerSecond = 12.0

    func play() {
        guard !isPlaying, let overlay, overlay.images.count > 1 else { return }
        isPlaying = true
        let step = 1.0 / Self.framesPerSecond
        timer = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(step) }
        }
    }

    func pause() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
    }

    private func tick(_ step: Double) {
        guard let overlay else { return }
        let last = Double(overlay.images.count - 1)
        if progress >= last {
            hold += step
            if hold >= Self.holdAtEnd {
                hold = 0
                progress = 0
            }
            return
        }
        progress = min(last, progress + step / Self.secondsPerHour)
    }
}

/// "Light · Moderate · Heavy · Snow" under a precipitation map.
struct PrecipitationLegend: View {
    var body: some View {
        HStack(spacing: 10) {
            swatch(0.3, "Light")
            swatch(3, "Moderate")
            swatch(12, "Heavy")
            swatch(2, "Snow", snow: true)
        }
        .font(.caption)
        .foregroundStyle(Palette.secondary)
    }

    private func swatch(_ mm: Float, _ title: String, snow: Bool = false) -> some View {
        let (r, g, b, _) = PrecipitationForecast.color(mm: mm, snow: snow)
        return HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(red: Double(r), green: Double(g), blue: Double(b)))
                .frame(width: 14, height: 8)
            Text(title)
        }
    }
}
