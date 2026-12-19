import SwiftUI

/// The first-launch screen, in the app's dashboard style: topography, a round glass badge, a light title
/// with an italic line in lime, a trail that draws itself as the timer, and a glass panel of promises.
struct WelcomeView: View {
    let onFinish: () -> Void

    private let duration: Double = 4
    @State private var start = Date()
    @State private var appeared = false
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
            TopoBackground(opacity: 1)
            glow
            VStack(spacing: 0) {
                EyebrowLabel("Hike and walk tracker")
                    .padding(.top, 72)
                    .opacity(appeared ? 1 : 0)
                Spacer()
                hero
                Spacer()
                trail
                    .padding(.bottom, 22)
                promises
                    .padding(.horizontal, 16)
                Text("Tap anywhere to continue")
                    .font(.footnote.italic())
                    .foregroundStyle(Palette.secondary)
                    .padding(.top, 14)
                    .padding(.bottom, 40)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { onFinish() }
        .accessibilityAction(named: "Continue") { onFinish() }
        .onAppear {
            start = Date()
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.8, bounce: 0.2)) {
                appeared = true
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

    /// A faint lime light behind the badge, like the glow under the reference's live cards.
    private var glow: some View {
        RadialGradient(colors: [Palette.lime.opacity(0.14), .clear], center: UnitPoint(x: 0.5, y: 0.4),
                       startRadius: 0, endRadius: 260)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }

    private var hero: some View {
        VStack(spacing: 22) {
            Image(systemName: "figure.hiking")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Palette.lime)
                .shadow(color: Palette.lime.opacity(0.6), radius: 10)
                .frame(width: 104, height: 104)
                .glassSurface(radius: 52)
                .overlay(Circle().strokeBorder(Palette.lime.opacity(0.35), lineWidth: 1).padding(6))
                .scaleEffect(appeared ? 1 : 0.8)
                .opacity(appeared ? 1 : 0)
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text("HikApp")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(Palette.primary)
                    .accessibilityAddTraits(.isHeader)
                Text("\(Text("Track your hike. ").foregroundStyle(Palette.secondary))\(Text("Leave no trace.").italic().foregroundStyle(Palette.lime))")
                    .font(.title3)
                    .multilineTextAlignment(.center)
            }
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
        .frame(height: 64)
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
    WelcomeView { }
}
