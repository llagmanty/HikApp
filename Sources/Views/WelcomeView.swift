import MapKit
import SwiftUI
import UIKit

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

    /// About 30 seconds on every launch (Miguel), so the orbit can be watched; a tap still skips it.
    private var duration: Double { 30 }
    @State private var start = Date()
    @State private var appeared = false
    @State private var camera: MapCameraPosition = .automatic
    /// Starts the orbit once the first camera is in place.
    @State private var orbiting = false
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
        }
        .task {
            guard !reduceMotion else { return }
            // Let the first camera settle, then start the orbit.
            guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
            orbiting = true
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
    /// Headings for the orbit's keyframes: every half degree after the start, to the end.
    private var orbitSteps: [Double] {
        (1...Int(duration * 2)).map { -15 + Double($0) / 2 }
    }

    private func orbit(heading: Double) -> MapCamera {
        let back = landmark.distance * 0.05
        let bearing = (heading + 180) * .pi / 180
        let latitude = landmark.latitude + back * cos(bearing) / 111_320
        let longitude = landmark.longitude + back * sin(bearing) / (111_320 * cos(landmark.latitude * .pi / 180))
        return MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                         distance: landmark.distance, heading: heading, pitch: 62)
    }

    private var landmarkMap: some View {
        Map(position: $camera, interactionModes: [])
            .mapStyle(.imagery(elevation: .realistic))
            // A slow, even turn around the landmark, 1° a second, interpolated every frame (Miguel,
            // Dec 20: the one-second steps it replaces paused and jumped at each step). The heading
            // turns at a constant speed; the centre follows the small circle that keeps the landmark
            // in the middle, as keyframes every half degree (a straight line between the ends would
            // drift it off centre).
            .mapCameraKeyframeAnimator(trigger: orbiting) { _ in
                KeyframeTrack(\MapCamera.heading) {
                    LinearKeyframe(-15 + duration, duration: duration)
                }
                KeyframeTrack(\MapCamera.centerCoordinate) {
                    for step in orbitSteps {
                        LinearKeyframe(orbit(heading: step).centerCoordinate, duration: 0.5)
                    }
                }
                KeyframeTrack(\MapCamera.distance) {
                    LinearKeyframe(landmark.distance, duration: duration)
                }
                KeyframeTrack(\MapCamera.pitch) {
                    LinearKeyframe(62, duration: duration)
                }
            }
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

/// The app's hiker (the SF Symbol "figure.hiking") in a round glass badge, walking. The symbol's upper
/// body and pole are kept as they are and rise and dip a little with each step; its legs are redrawn in the same shape and width and swing
/// through a walk cycle. With Reduce Motion the hiker holds a mid-stride pose.
private struct WalkingBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One full stride (two steps) every 1.1 seconds, an easy hiking pace.
    private let strideDuration = 1.1

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let phase = reduceMotion ? 0.8 : time / strideDuration * 2 * .pi
            WalkingHiker(pose: HikerPose(phase: phase))
                // The symbol's height at 34 pt, light; wide enough for the stride and the pole.
                .frame(width: 44, height: 44)
                .offset(x: -1)
        }
        .frame(width: 80, height: 80)
        .glassSurface(radius: 40)
        .overlay(Circle().strokeBorder(Palette.lime.opacity(0.35), lineWidth: 1).padding(5))
        .accessibilityHidden(true)
    }
}

/// Draws the hiking symbol with walking legs, in lime with a soft glow.
private struct WalkingHiker: View {
    let pose: HikerPose

    /// The symbol's head, backpack, body, arm and pole (everything above the hips, plus the pole),
    /// drawn once from the symbol at 200 pt.
    private static let upperBody: UIImage? = {
        let config = UIImage.SymbolConfiguration(pointSize: 200, weight: .light)
        guard let symbol = UIImage(systemName: "figure.hiking", withConfiguration: config)?
            .withTintColor(.black, renderingMode: .alwaysOriginal) else { return nil }
        let space = HikerPose.symbolSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: space, format: format).image { _ in
            let keep = UIBezierPath(rect: CGRect(x: 0, y: 0, width: HikerPose.poleColumn.minX, height: HikerPose.waist))
            keep.append(UIBezierPath(rect: HikerPose.poleColumn))
            keep.addClip()
            symbol.draw(in: CGRect(origin: .zero, size: space))
            UIColor.black.setFill()
            UIBezierPath(roundedRect: HikerPose.hips, cornerRadius: 13).fill()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }()

    var body: some View {
        let upperBody = Self.upperBody
        Canvas { context, size in
            guard let upperBody else { return }
            let space = HikerPose.symbolSize
            let unit = size.height / space.height
            // Centre the symbol across the canvas.
            context.translateBy(x: (size.width - space.width * unit) / 2, y: 0)
            context.scaleBy(x: unit, y: unit)
            let lime = Palette.lime

            func line(_ points: [CGPoint]) -> Path {
                var path = Path()
                path.addLines(points)
                return path
            }
            func style(_ width: CGFloat) -> StrokeStyle {
                StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
            }
            let nearLeg = line(pose.nearLeg)

            // Body and far leg, leaving a thin gap around the near leg as in the symbol.
            // (A clip, not a blend mode, so nothing is drawn off screen.)
            var behind = context
            behind.clip(to: nearLeg.strokedPath(style(HikerPose.legWidth + 2 * HikerPose.gap)), options: .inverse)
            var image = behind.resolve(Image(uiImage: upperBody))
            image.shading = .color(lime)
            behind.draw(image, in: CGRect(x: 0, y: pose.bob, width: space.width, height: space.height))
            behind.stroke(line(pose.farLeg), with: .color(lime), style: style(HikerPose.legWidth))

            context.stroke(nearLeg, with: .color(lime), style: style(HikerPose.legWidth))
        }
        .shadow(color: Palette.lime.opacity(0.6), radius: 5)
    }
}

/// The hiker's legs at one moment of the walk cycle, in the space of the symbol drawn at 200 pt
/// (184 × 259, y down). `phase` runs through 2π per stride; the far leg is half a stride behind.
nonisolated struct HikerPose: Equatable {
    static let symbolSize = CGSize(width: 184, height: 259)
    /// Where the symbol's feet touch the ground.
    static let ground: CGFloat = 231
    /// Everything of the symbol below this line (its legs) is redrawn.
    static let waist: CGFloat = 150
    static let poleColumn = CGRect(x: 140, y: 0, width: 20, height: 259)
    /// Rounds off the body where the symbol is cut.
    static let hips = CGRect(x: 62, y: 126, width: 34, height: 28)
    static let legWidth: CGFloat = 21.5
    static let gap: CGFloat = 4.5
    private static let hipX: CGFloat = 79
    private static let symbolHipY: CGFloat = 142
    private static let thigh: CGFloat = 41
    private static let shin: CGFloat = 56

    /// How far the body is raised (negative) so the lower foot stands on the ground.
    let bob: CGFloat
    let hip: CGPoint
    /// Hip, knee, foot.
    let farLeg: [CGPoint]
    /// From halfway down the thigh, then knee and foot, as the symbol's front leg starts below the body.
    let nearLeg: [CGPoint]

    init(phase: Double) {
        let near = Self.leg(phase: phase, hip: CGPoint(x: Self.hipX, y: 0))
        let far = Self.leg(phase: phase + .pi, hip: CGPoint(x: Self.hipX, y: 0))
        let hipY = Self.ground - max(near[2].y, far[2].y)
        bob = hipY - Self.symbolHipY
        hip = CGPoint(x: Self.hipX, y: hipY)
        let lift = { (point: CGPoint) in CGPoint(x: point.x, y: point.y + hipY) }
        farLeg = far.map(lift)
        let nearPoints = near.map(lift)
        let start = CGPoint(x: (nearPoints[0].x + nearPoints[1].x) / 2, y: (nearPoints[0].y + nearPoints[1].y) / 2)
        nearLeg = [start, nearPoints[1], nearPoints[2]]
    }

    /// The thigh swings ±22° from the hip; the knee bends while the leg swings forward.
    private static func leg(phase: Double, hip: CGPoint) -> [CGPoint] {
        let thighAngle = 22 * sin(phase) * .pi / 180
        let bend = (6 + 42 * pow(max(0, cos(phase)), 1.5)) * .pi / 180
        let knee = CGPoint(x: hip.x + thigh * sin(thighAngle), y: hip.y + thigh * cos(thighAngle))
        let shinAngle = thighAngle - bend
        let foot = CGPoint(x: knee.x + shin * sin(shinAngle), y: knee.y + shin * cos(shinAngle))
        return [hip, knee, foot]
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
