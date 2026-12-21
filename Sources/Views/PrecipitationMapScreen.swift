import MapKit
import SwiftUI
import WeatherKit

/// Rain and snow for the next 12 hours around you, animated on a map (Miguel, Dec 20 2026), in the
/// Hiker Hub. Play or pause, or drag the slider to any hour. The forecast is Apple Weather's
/// (see `PrecipitationForecast`).
struct PrecipitationMapScreen: View {
    let center: CLLocationCoordinate2D?

    @State private var manager = PrecipitationManager.shared
    @State private var animator = PrecipitationAnimator()
    @State private var hour = 0
    @State private var scrub = 0.0
    @State private var playing = true
    @AppStorage(WeatherManager.enabledKey) private var weatherEnabled = true
    @AppStorage(MapStyleSetting.storageKey) private var mapStyle: MapStyleSetting = .satellite
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .bottom) {
            // The map fills the screen, under the bar too.
            PrecipitationMapView(forecast: manager.forecast, center: center, style: mapStyle, animator: animator)
                .ignoresSafeArea()
            panel
                .overMap(mapStyle)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        // Just the map (Miguel): no bar and no blurred band over it. The back button and title float
        // on the map, where the system bar would put them.
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .top) { topBar }
        .task {
            animator.onHour = { value in
                hour = value
                if animator.isPlaying { scrub = Double(value) }
            }
            if let center { await manager.loadIfNeeded(center: center) }
        }
        .onChange(of: manager.forecast?.loadedAt) {
            hour = 0
            scrub = 0
            playing = !reduceMotion
        }
        .onDisappear { animator.pause() }
    }

    // MARK: - Top

    private var topBar: some View {
        ZStack {
            Text("Precipitation")
                .font(.headline)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 4, y: 1)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel("Back")
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    // MARK: - Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !weatherEnabled {
                message("Weather is off", "Turn on Weather in Settings to see rain and snow on the map.")
            } else if center == nil {
                message("Finding you", "The forecast is for the area around you.")
            } else if let forecast = manager.forecast {
                header(forecast)
                if forecast.hasPrecipitation {
                    controls(forecast)
                    PrecipitationLegend()
                }
            } else if manager.failed {
                VStack(alignment: .leading, spacing: 8) {
                    message("Forecast unavailable", "Apple Weather couldn't be reached.")
                    Button("Try Again") {
                        Task { if let center { await manager.loadIfNeeded(center: center) } }
                    }
                    .font(.subheadline.weight(.semibold))
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading the forecast…").foregroundStyle(Palette.secondary)
                }
            }
            AppleWeatherAttribution()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(radius: 22)
    }

    private func header(_ forecast: PrecipitationForecast) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(timeLabel(forecast))
                    .font(.system(size: 28, weight: .light).monospacedDigit())
                    .foregroundStyle(Palette.primary)
                    .contentTransition(.numericText())
                Text(summary(forecast))
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
            }
            Spacer()
            if forecast.hasPrecipitation {
                Button {
                    togglePlay()
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(Palette.accent.opacity(0.18), in: Circle())
                }
                .accessibilityLabel(playing ? "Pause" : "Play")
            }
        }
    }

    private func controls(_ forecast: PrecipitationForecast) -> some View {
        let last = Double(max(1, forecast.dates.count - 1))
        return VStack(spacing: 4) {
            Slider(value: Binding(get: { scrub }, set: { value in
                if playing { togglePlay() }
                scrub = value
                animator.progress = value
            }), in: 0...last)
            .accessibilityLabel("Hour")
            .accessibilityValue(timeLabel(forecast))
            HStack {
                Text("Now")
                Spacer()
                Text(forecast.dates.last.map { $0.formatted(date: .omitted, time: .shortened) } ?? "")
            }
            .font(.caption2)
            .foregroundStyle(Palette.secondary)
        }
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(Palette.primary)
            Text(detail).font(.footnote).foregroundStyle(Palette.secondary)
        }
    }

    private func togglePlay() {
        playing.toggle()
        if playing { animator.play() } else { animator.pause() }
    }

    private func timeLabel(_ forecast: PrecipitationForecast) -> String {
        guard hour > 0, forecast.dates.indices.contains(hour) else { return "Now" }
        return forecast.dates[hour].formatted(date: .omitted, time: .shortened)
    }

    private func summary(_ forecast: PrecipitationForecast) -> String {
        guard forecast.hasPrecipitation else { return "No rain or snow expected in the next 12 hours" }
        guard let first = forecast.firstHereIndex else { return "Rain or snow nearby in the next 12 hours" }
        if first == 0 { return "Rain or snow where you are now" }
        return "Rain or snow where you are from \(forecast.dates[first].formatted(date: .omitted, time: .shortened))"
    }
}

/// The map under the precipitation screen: your area, with the forecast drawn and animated over it.
struct PrecipitationMapView: UIViewRepresentable {
    let forecast: PrecipitationForecast?
    let center: CLLocationCoordinate2D?
    let style: MapStyleSetting
    let animator: PrecipitationAnimator

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 2_000, maxCenterCoordinateDistance: 400_000)
        MapLook.apply(to: map, dark: context.environment.colorScheme == .dark, style: style)
        if let center {
            map.setRegion(MKCoordinateRegion(center: center, latitudinalMeters: 34_000, longitudinalMeters: 34_000), animated: false)
        }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        guard coordinator.loadedAt != forecast?.loadedAt else { return }
        coordinator.loadedAt = forecast?.loadedAt
        map.removeOverlays(map.overlays)
        animator.pause()
        guard let forecast, forecast.hasPrecipitation else {
            animator.overlay = nil
            return
        }
        let overlay = PrecipitationOverlay(forecast: forecast)
        animator.overlay = overlay
        map.addOverlay(overlay, level: .aboveRoads)
        map.setVisibleMapRect(overlay.boundingMapRect, edgePadding: UIEdgeInsets(top: 110, left: 12, bottom: 260, right: 12), animated: false)
        animator.progress = 0
        if !UIAccessibility.isReduceMotionEnabled { animator.play() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(animator: animator) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        let animator: PrecipitationAnimator
        var loadedAt: Date?

        init(animator: PrecipitationAnimator) {
            self.animator = animator
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard overlay is PrecipitationOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = PrecipitationRenderer(overlay: overlay)
            animator.renderer = renderer
            return renderer
        }
    }
}

/// The Apple Weather mark and its legal link, required wherever WeatherKit data is shown.
struct AppleWeatherAttribution: View {
    @State private var attribution: AppleWeatherAttribution.Info?
    @Environment(\.colorScheme) private var colorScheme

    struct Info {
        let light: URL
        let dark: URL
        let legal: URL
    }

    var body: some View {
        HStack(spacing: 8) {
            if let attribution {
                AsyncImage(url: colorScheme == .dark ? attribution.dark : attribution.light) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text(" Weather").font(.caption2.weight(.semibold))
                }
                .frame(height: 11)
                .accessibilityLabel("Apple Weather")
                Link("Legal", destination: attribution.legal)
                    .font(.caption2)
            } else {
                Text(" Weather").font(.caption2.weight(.semibold)).foregroundStyle(Palette.secondary)
            }
        }
        .foregroundStyle(Palette.secondary)
        .task {
            guard attribution == nil, let a = try? await WeatherService.shared.attribution else { return }
            attribution = Info(light: a.combinedMarkLightURL, dark: a.combinedMarkDarkURL, legal: a.legalPageURL)
        }
    }
}
