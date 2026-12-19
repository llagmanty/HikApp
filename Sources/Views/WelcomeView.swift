import MapKit
import SwiftUI

/// The start screen: a slow 3D satellite orbit of the best-known sight in the biggest city near where
/// the app was last used (the CN Tower on first launch), with the title, a trail that fills in lime as
/// the timer, and on first launch a glass panel of promises.
///
/// It sits over satellite imagery, so it uses the dark palette in light and dark mode, like every
/// other overlay on the satellite map.
struct WelcomeView: View {
    let landmark: Landmark
    /// First launch: the full welcome with the promises. Later launches: a short start screen.
    let firstLaunch: Bool
    let onFinish: () -> Void

    private var duration: Double { firstLaunch ? 4 : 3 }
    @State private var start = Date()
    @State private var appeared = false
    @State private var camera: MapCameraPosition = .automatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The tour pins the trail part-way and keeps the screen open.
    private var pinnedProgress: Double? {
        #if DEBUG && targetEnvironment(simulator)
        TourDriver.shared.showWelcome ? 0.64 : nil
        #else
        nil
        #endif
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            landmarkMap
            shade
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    EyebrowLabel(firstLaunch ? "Hike and walk tracker" : "Welcome back")
                    landmarkTag
                }
                .padding(.top, 70)
                .opacity(appeared ? 1 : 0)
                Spacer()
                hero
                    .padding(.bottom, 26)
                trail
                    .padding(.bottom, firstLaunch ? 20 : 8)
                if firstLaunch {
                    promises
                        .padding(.horizontal, 16)
                }
                Text("Tap anywhere to continue")
                    .font(.footnote.italic())
                    .foregroundStyle(Palette.secondary)
                    .padding(.top, 14)
                    .padding(.bottom, 40)
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture { onFinish() }
        .accessibilityAction(named: "Continue") { onFinish() }
        .onAppear {
            start = Date()
            camera = .camera(orbit(heading: -15))
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.8, bounce: 0.2)) {
                appeared = true
            }
            guard !reduceMotion else { return }
            // A slow turn around the landmark, 1° a second.
            withAnimation(.linear(duration: 30)) {
                camera = .camera(orbit(heading: 15))
            }
        }
        .task {
            guard pinnedProgress == nil else { return }
            // Cancelled if the user taps through first, so onFinish runs only once.
            guard (try? await Task.sleep(for: .seconds(duration))) != nil else { return }
            onFinish()
        }
    }

    // MARK: - Layers

    /// The camera looks at a point a little in front of the landmark, so the landmark stands in the
    /// open upper half of the screen, above the title.
    private func orbit(heading: Double) -> MapCamera {
        let back = landmark.distance * 0.16
        let bearing = (heading + 180) * .pi / 180
        let latitude = landmark.latitude + back * cos(bearing) / 111_320
        let longitude = landmark.longitude + back * sin(bearing) / (111_320 * cos(landmark.latitude * .pi / 180))
        return MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                         distance: landmark.distance, heading: heading, pitch: 65)
    }

    private var landmarkMap: some View {
        Map(position: $camera, interactionModes: [])
            .mapStyle(.imagery(elevation: .realistic))
            .mapControls { MapCompass().mapControlVisibility(.hidden) }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Darkens the sky and the ground behind the text, and leaves the landmark clear in the middle.
    private var shade: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Palette.background.opacity(0.75), Palette.background.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 240)
            Spacer()
            LinearGradient(stops: [
                .init(color: Palette.background.opacity(0), location: 0),
                .init(color: Palette.background.opacity(0.7), location: 0.35),
                .init(color: Palette.background.opacity(0.94), location: 1),
            ], startPoint: .top, endPoint: .bottom)
                .frame(height: firstLaunch ? 560 : 440)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// Where the view is: a glass capsule with a lime pin and the city.
    private var landmarkTag: some View {
        HStack(spacing: 7) {
            Image(systemName: "mappin.and.ellipse")
                .font(.footnote)
                .foregroundStyle(Palette.lime)
                .shadow(color: Palette.lime.opacity(0.7), radius: 4)
            Text(landmark.city)
                .font(.subheadline)
                .foregroundStyle(Palette.primary)
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
        .glassSurface(radius: 17)
        .accessibilityElement(children: .combine)
    }

    private var hero: some View {
        VStack(spacing: 18) {
            WalkingBadge()
                .scaleEffect(appeared ? 1 : 0.8)
                .opacity(appeared ? 1 : 0)

            VStack(spacing: 8) {
                Text("HikApp")
                    .font(.system(size: 50, weight: .light))
                    .foregroundStyle(Palette.primary)
                    .accessibilityAddTraits(.isHeader)
                Text("\(Text("Track your hike. ").foregroundStyle(Palette.secondary))\(Text("Leave no trace.").italic().foregroundStyle(Palette.lime))")
                    .font(.title3)
                    .multilineTextAlignment(.center)
            }
            .shadow(color: .black.opacity(0.35), radius: 8)
            .offset(y: appeared ? 0 : 12)
            .opacity(appeared ? 1 : 0)
        }
        .padding(.horizontal, 32)
    }

    /// An elevation trail across the screen that fills in lime as the screen's timer runs.
    private var trail: some View {
        TimelineView(.animation(paused: pinnedProgress != nil)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            let progress = pinnedProgress ?? min(1, max(0, elapsed / duration))
            TrailProfile(progress: reduceMotion ? 1 : progress)
        }
        .frame(height: 56)
        .padding(.horizontal, 24)
        .opacity(appeared ? 1 : 0)
        .accessibilityHidden(true)
    }

    /// The privacy promises, as cells on one glass panel.
    private var promises: some View {
        HStack(spacing: 0) {
            promise(icon: "person.crop.circle.badge.xmark", title: "No login", detail: "No account, ever")
            divider
            promise(icon: "icloud.slash", title: "No cloud", detail: "Nothing is uploaded")
            divider
            promise(icon: "iphone", title: "On device", detail: "Yours alone")
        }
        .padding(.vertical, 16)
        .glassSurface(radius: 26)
        .offset(y: appeared ? 0 : 20)
        .opacity(appeared ? 1 : 0)
    }

    private var divider: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(width: 1, height: 56)
    }

    private func promise(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Palette.lime)
                .frame(width: 32, height: 32)
                .background(Palette.lime.opacity(0.12), in: Circle())
                .overlay(Circle().strokeBorder(Palette.lime.opacity(0.35), lineWidth: 1))
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Palette.primary)
            Text(detail)
                .font(.caption.italic())
                .foregroundStyle(Palette.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The hiker in a round glass badge, walking: legs swing and bend at the knee, the pole arm swings,
/// and the body rises and dips with each step. With Reduce Motion the hiker holds a mid-stride pose.
private struct WalkingBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One full stride (two steps) every 1.1 seconds, an easy hiking pace.
    private let strideDuration = 1.1

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let phase = reduceMotion ? 0.7 : time / strideDuration * 2 * .pi
            WalkingHiker(pose: HikerPose(phase: phase))
                .frame(width: 46, height: 46)
                .offset(x: -1, y: -1)
        }
        .frame(width: 80, height: 80)
        .glassSurface(radius: 40)
        .overlay(Circle().strokeBorder(Palette.lime.opacity(0.35), lineWidth: 1).padding(5))
        .accessibilityHidden(true)
    }
}

/// Draws a `HikerPose` in lime with a soft glow; the far leg is dimmer, for depth.
private struct WalkingHiker: View {
    let pose: HikerPose

    var body: some View {
        Canvas { context, size in
            let unit = size.width / HikerPose.size
            // One glow around the whole figure, drawn as a single layer.
            context.addFilter(.shadow(color: Palette.lime.opacity(0.55), radius: 6))
            context.drawLayer { context in
            context.scaleBy(x: unit, y: unit)
            let lime = Palette.lime
            func limb(_ points: [CGPoint], width: CGFloat, color: Color) {
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            limb(pose.farLeg, width: 3.5, color: lime.opacity(0.45))
            context.fill(Path(roundedRect: pose.backpack, cornerRadius: 2.6), with: .color(lime))
            limb([pose.shoulder, pose.hip], width: 4.8, color: lime)
            limb(pose.nearLeg, width: 3.6, color: lime)
            limb(pose.pole, width: 1.7, color: lime)
            limb(pose.arm, width: 2.9, color: lime)
            let head = pose.head
            context.fill(Path(ellipseIn: CGRect(x: head.x - 3.4, y: head.y - 3.4, width: 6.8, height: 6.8)), with: .color(lime))
            }
        }
    }
}

/// A hiker's body at one moment of the walk cycle, in a 44 × 44 box (y down).
/// `phase` runs through 2π per stride; the far leg is half a stride behind the near one.
nonisolated struct HikerPose: Equatable {
    static let size: CGFloat = 44
    private static let thigh: CGFloat = 8.6
    private static let shin: CGFloat = 8.4

    let head: CGPoint
    let shoulder: CGPoint
    let hip: CGPoint
    let backpack: CGRect
    let nearLeg: [CGPoint]
    let farLeg: [CGPoint]
    /// Shoulder, elbow, hand, on the near side.
    let arm: [CGPoint]
    /// From just above the hand down to the tip.
    let pole: [CGPoint]

    init(phase: Double) {
        // Lowest when the legs are spread, highest as they pass each other.
        let bob = 1.4 * abs(sin(phase))
        hip = CGPoint(x: 19, y: 22.5 + bob)
        shoulder = CGPoint(x: 21, y: 12 + bob)
        head = CGPoint(x: 22.6, y: 6.6 + bob)
        backpack = CGRect(x: 12.2, y: 11.6 + bob, width: 5.4, height: 9.4)
        nearLeg = Self.leg(phase: phase, hip: hip)
        farLeg = Self.leg(phase: phase + .pi, hip: hip)
        (arm, pole) = Self.poleArm(phase: phase + .pi, shoulder: shoulder)
    }

    /// Hip, knee, ankle, toe. The thigh swings ±26°; the knee bends while the leg swings forward.
    private static func leg(phase: Double, hip: CGPoint) -> [CGPoint] {
        let thighAngle = 26 * sin(phase) * .pi / 180
        let bend = (55 * pow(max(0, cos(phase)), 1.4) + 6) * .pi / 180
        let knee = CGPoint(x: hip.x + thigh * sin(thighAngle), y: hip.y + thigh * cos(thighAngle))
        let shinAngle = thighAngle - bend
        let ankle = CGPoint(x: knee.x + shin * sin(shinAngle), y: knee.y + shin * cos(shinAngle))
        let toe = CGPoint(x: ankle.x + 2.6 * cos(shinAngle * 0.3), y: ankle.y - 0.2)
        return [hip, knee, ankle, toe]
    }

    /// The arm swings opposite the near leg and carries the trekking pole.
    private static func poleArm(phase: Double, shoulder: CGPoint) -> ([CGPoint], [CGPoint]) {
        let upper = (18 + 22 * sin(phase)) * .pi / 180
        let elbow = CGPoint(x: shoulder.x + 5.6 * sin(upper * 0.6), y: shoulder.y + 5.6 * cos(upper * 0.6))
        let lower = upper + 55 * .pi / 180
        let hand = CGPoint(x: elbow.x + 5 * sin(lower), y: elbow.y + 5 * cos(lower))
        let tilt = (8 + 14 * sin(phase)) * .pi / 180
        let length = min(20, (39.5 - hand.y) / cos(tilt))
        let top = CGPoint(x: hand.x - 0.6, y: hand.y - 3.2)
        let tip = CGPoint(x: hand.x + length * sin(tilt), y: hand.y + length * cos(tilt))
        return ([shoulder, elbow, hand], [top, tip])
    }
}

/// A made-up elevation profile: faint dashed ahead, lime with a glow and a soft fill behind the
/// glowing dot, like the live charts in the app.
private struct TrailProfile: View {
    let progress: Double

    private static let heights: [Double] = [0.18, 0.30, 0.26, 0.44, 0.38, 0.58, 0.50, 0.72, 0.64, 0.86, 0.70, 0.62, 0.78]

    var body: some View {
        Canvas { context, size in
            let path = Self.path(in: size)
            let lime = Palette.lime

            // Faint guide lines, as behind the compact elevation chart.
            for fraction in [0.25, 0.6, 0.95] {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: size.height * fraction))
                line.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
                context.stroke(line, with: .color(Palette.hairline), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            }

            // The trail still ahead.
            context.stroke(path, with: .color(Palette.tertiary.opacity(0.7)),
                           style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [3, 4]))

            guard progress > 0.001 else { return }
            let walked = path.trimmedPath(from: 0, to: progress)
            let end = walked.currentPoint ?? .zero

            // Soft fill under the walked part.
            var area = walked
            area.addLine(to: CGPoint(x: end.x, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(
                Gradient(colors: [lime.opacity(0.22), lime.opacity(0)]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: size.height)))

            // The walked line with its glow.
            var glowing = context
            glowing.addFilter(.shadow(color: lime.opacity(0.7), radius: 6))
            glowing.stroke(walked, with: .color(lime), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

            // The glowing dot at the walker's position.
            context.fill(Path(ellipseIn: CGRect(x: end.x - 9, y: end.y - 9, width: 18, height: 18)),
                         with: .color(lime.opacity(0.22)))
            glowing.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(lime))
        }
    }

    /// A smooth curve through the heights (higher values sit higher on screen).
    static func path(in size: CGSize) -> Path {
        let inset: CGFloat = 10
        let points = heights.enumerated().map { index, height in
            CGPoint(x: inset + (size.width - inset * 2) * CGFloat(index) / CGFloat(heights.count - 1),
                    y: inset + (size.height - inset * 2) * (1 - height))
        }
        var path = Path()
        path.move(to: points[0])
        for index in 1..<points.count {
            let previous = points[index - 1], point = points[index]
            let midX = (previous.x + point.x) / 2
            path.addCurve(to: point, control1: CGPoint(x: midX, y: previous.y), control2: CGPoint(x: midX, y: point.y))
        }
        return path
    }
}

#Preview {
    WelcomeView(landmark: .cnTower, firstLaunch: true) { }
}
