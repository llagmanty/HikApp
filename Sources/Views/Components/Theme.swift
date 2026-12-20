import SwiftUI
import UIKit

// HikApp's look, from the references in docs/design:
// - Colour: Woodland Green in dark mode, Sage Porcelain in light mode. Red and amber only for meaning.
// - Type: large numbers in a light weight with tabular digits; units small and muted;
//   short labels in sentence case under the number (Tesar, the globe). Mono uppercase only for map tags.
// - Surfaces: near-black green panels with a hairline edge over maps and topography.

private func dynamic(dark: UInt32, light: UInt32, darkAlpha: CGFloat = 1, lightAlpha: CGFloat = 1) -> UIColor {
    UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(hex: dark, alpha: darkAlpha) : UIColor(hex: light, alpha: lightAlpha)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// The app's accent: olive (#A1AB74) in dark mode, deep green (#385841) in light mode.
    /// Defined here as well as in the AccentColor asset, so it never falls back to system blue.
    static let appAccent = dynamic(dark: 0xA1AB74, light: 0x385841)
    /// The route line: pale lime on dark imagery, deep green on the light map.
    static let routeLine = dynamic(dark: 0xD9E3A6, light: 0x385841)

    /// Effort colours for the route and its markers, as in the reference's status badges:
    /// lime (easy), yellow (moderate), amber (hard), red (max). Brighter on a dark backdrop
    /// (satellite, or the map in dark mode), deeper on the light map. No effort known: the route line.
    static func effort(_ effort: Effort?, darkBackdrop: Bool) -> UIColor {
        guard let effort else {
            return routeLine.resolvedColor(with: UITraitCollection(userInterfaceStyle: darkBackdrop ? .dark : .light))
        }
        switch (effort, darkBackdrop) {
        case (.easy, true): return UIColor(hex: 0xCFE39A)
        case (.moderate, true): return UIColor(hex: 0xF3D35B)
        case (.hard, true): return UIColor(hex: 0xF29A3F)
        case (.max, true): return UIColor(hex: 0xF0565B)
        case (.easy, false): return UIColor(hex: 0x5E7A2E)
        case (.moderate, false): return UIColor(hex: 0xA8840F)
        case (.hard, false): return UIColor(hex: 0xC0611B)
        case (.max, false): return UIColor(hex: 0xC8323A)
        }
    }
    /// Tag background on maps.
    static let tagBackground = UIColor(hex: 0x0B1514, alpha: 0.88)
    static let tagText = UIColor(hex: 0xEDEED7)
    static let finishRed = UIColor(hex: 0xE5484D)
}

/// Named colours. Dark: Woodland Green (#0B1514, #1D3228, #385841, #699B7A, #A1AB74).
/// Light: Sage Porcelain (#EDEED7, #748E7C, #A3B7A7, #CEDBCB, #AB9C7A).
enum Palette {
    /// Screen background.
    static let background = Color(dynamic(dark: 0x0B1514, light: 0xEDEED7))
    /// Cards on the background.
    static let card = Color(dynamic(dark: 0x13211F, light: 0xF6F6E9))
    /// Panels floating over a map.
    static let panel = Color(dynamic(dark: 0x0B1514, light: 0xEDEED7, darkAlpha: 0.92, lightAlpha: 0.94))
    /// Light tint over a partial blur, so see-through panels keep the palette colour while the map shows through.
    static let glassTint = Color(dynamic(dark: 0x0B1514, light: 0xEDEED7, darkAlpha: 0.18, lightAlpha: 0.14))
    /// Hairline edge of cards and panels.
    static let hairline = Color(dynamic(dark: 0xFFFFFF, light: 0x748E7C, darkAlpha: 0.08, lightAlpha: 0.22))
    /// Edge of cards: brighter at the top, fading down, like light catching glass.
    static let edge = LinearGradient(
        colors: [Color(dynamic(dark: 0xFFFFFF, light: 0x748E7C, darkAlpha: 0.16, lightAlpha: 0.30)),
                 Color(dynamic(dark: 0xFFFFFF, light: 0x748E7C, darkAlpha: 0.04, lightAlpha: 0.12))],
        startPoint: .top, endPoint: .bottom
    )
    static let primary = Color(dynamic(dark: 0xEDEED7, light: 0x1D3228))
    static let secondary = Color(dynamic(dark: 0x8EA595, light: 0x6A8272))
    static let tertiary = Color(dynamic(dark: 0x4F6659, light: 0xA3B7A7))
    /// The accent: olive in dark mode, deep green in light mode.
    static let accent = Color(UIColor.appAccent)
    /// Data series and quiet highlights.
    static let sage = Color(dynamic(dark: 0x699B7A, light: 0x748E7C))
    /// Pale lime for live data: chart lines, their end dots, and "good" status (farming dashboard reference).
    static let lime = Color(dynamic(dark: 0xCFE39A, light: 0x5E7A2E))
    /// Sky blue, only for humidity.
    static let sky = Color(dynamic(dark: 0x8DB8E8, light: 0x3F6F9F))
    /// Warm highlight, for elevation.
    static let sand = Color(dynamic(dark: 0xC2B48E, light: 0xAB9C7A))
    /// Filled main button: porcelain on dark, deep green on light.
    static let buttonFill = Color(dynamic(dark: 0xEDEED7, light: 0x1D3228))
    static let buttonText = Color(dynamic(dark: 0x0B1514, light: 0xEDEED7))
    /// Meaning only.
    static let alert = Color(UIColor.finishRed)
    static let caution = Color(UIColor(hex: 0xE8A33D))

    /// Effort colour for legends and labels (the bright set; the light-map set where the screen is light).
    static func effort(_ effort: Effort) -> Color {
        Color(UIColor { traits in
            UIColor.effort(effort, darkBackdrop: traits.userInterfaceStyle == .dark)
        })
    }
}

extension Color {
    static let appBackground = Palette.background
    static let cardBackground = Palette.card
}

// MARK: - Backgrounds

/// The screen background: palette colour with faint topographic lines.
struct TopoBackground: View {
    var opacity: Double = 0.55

    var body: some View {
        ZStack {
            Palette.background
            Image("Topography")
                .resizable()
                .scaledToFill()
                .opacity(opacity)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Palette background with topography, behind a scrolling screen.
    func topoBackground(opacity: Double = 0.35) -> some View {
        background { TopoBackground(opacity: opacity) }
    }

    /// The see-through surface for everything floating over a map (recording panel, island, rail
    /// buttons, weather pill): a light blur, a faint palette tint and a hairline edge.
    func glassSurface(radius: CGFloat) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(0.84)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Palette.glassTint)
            // Soft light from the top left, as on the reference glass cards.
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.07), .clear], startPoint: .topLeading, endPoint: .center))
        }
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Palette.edge, lineWidth: 1)
        )
    }

    /// A card or panel surface with a hairline edge.
    func surface(_ fill: Color = Palette.card, radius: CGFloat = 18) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fill)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.05), .clear], startPoint: .topLeading, endPoint: .center))
        }
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Palette.edge, lineWidth: 1))
    }
}

// MARK: - Text

/// A short label in sentence case: under a number, above a value, or as a small heading.
struct EyebrowLabel: View {
    let text: String
    var systemImage: String?
    var color: Color?

    init(_ text: String, systemImage: String? = nil, color: Color? = nil) {
        self.text = text
        self.systemImage = systemImage
        self.color = color
    }

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .imageScale(.small)
            }
            Text(text)
        }
        .font(.footnote.italic())
        .foregroundStyle(color ?? Palette.secondary)
        .lineLimit(1)
    }
}

/// A section heading, as in "This hike" or "Details".
struct SectionTitle: View {
    let text: String
    var trailing: String?

    init(_ text: String, trailing: String? = nil) {
        self.text = text
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.footnote.italic())
                    .foregroundStyle(Palette.tertiary)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// A formatted value with its numbers large and light, and its units small: "5.53 km", "1 h 8 min".
struct MetricText: View {
    let value: String
    var size: CGFloat = 28

    init(_ value: String, size: CGFloat = 28) {
        self.value = value
        self.size = size
    }

    var body: some View {
        let parts = value.split(separator: " ").map(String.init)
        let weight: Font.Weight = size >= 24 ? .light : .regular
        parts.enumerated().reduce(Text("")) { text, item in
            let (index, part) = item
            let isNumber = part.first.map { $0.isNumber || $0 == "–" || $0 == "-" } ?? false
            let piece = isNumber
                ? Text(part).font(.system(size: size, weight: weight).monospacedDigit())
                : Text(part).font(.system(size: max(11, size * 0.45))).foregroundStyle(Palette.secondary)
            return index == 0 ? piece : Text("\(text)\(Text(" ").font(.system(size: size * 0.3)))\(piece)")
        }
        .foregroundStyle(Palette.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// A map tag: mono uppercase text on a near-black box, with an optional coloured bar on the left.
struct MapTag: View {
    let text: String
    var bar: Color?

    var body: some View {
        HStack(spacing: 6) {
            if let bar {
                Rectangle().fill(bar).frame(width: 2)
            }
            Text(text.uppercased())
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(Color(UIColor.tagText))
                .padding(.trailing, 6)
                .padding(.leading, bar == nil ? 6 : 0)
        }
        .frame(height: 20)
        .background(Color(UIColor.tagBackground), in: RoundedRectangle(cornerRadius: 3))
        .fixedSize()
    }
}

// MARK: - Cards

/// One value with a short label under it, as in Tesar's condition cards.
struct MetricCard: View {
    let label: String
    let value: String
    var systemImage: String?
    /// Only for meaning, for example red for heart rate.
    var tint: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            MetricText(value, size: 26)
            EyebrowLabel(label, systemImage: systemImage, color: tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .surface(radius: 14)
        .accessibilityElement(children: .combine)
    }
}

/// A heading and a grid of cards.
struct MetricGroup<Content: View>: View {
    let title: String
    var columns = 2
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
                content
            }
        }
    }
}

/// A label above a value, in a two-column list, as in Tesar's "What the twin sees".
struct KeyValue: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.footnote.italic())
                .foregroundStyle(Palette.secondary)
            Text(value)
                .font(.body.monospacedDigit())
                .foregroundStyle(Palette.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Buttons

/// The main action: a filled capsule, porcelain on dark and deep green on light.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Palette.buttonText)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Palette.buttonFill, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A secondary action: an outlined capsule.
struct OutlineButtonStyle: ButtonStyle {
    var color: Color = Palette.primary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.regular))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 50)
            .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A small square button for the rail over the map.
struct RailButton: View {
    let title: String
    let systemImage: String
    /// 44 pt on maps; 48 pt where it sits beside the 48 pt weather widget, so the two line up.
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size > 44 ? 18 : 16, weight: .regular))
                .foregroundStyle(Palette.primary)
                .frame(width: size, height: size)
                .glassSurface(radius: size > 44 ? 16 : 12)
        }
        .accessibilityLabel(title)
    }
}

// MARK: - Status

/// A status chip, as in the reference's "Online" and "Working": a dot and a word on a tinted capsule.
struct StatusChip: View {
    let text: String
    let color: Color
    var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "circle.fill")
                .font(.system(size: 6))
                .foregroundStyle(color)
                .shadow(color: color.opacity(0.8), radius: 3)
                .symbolEffect(.pulse, options: .repeating, isActive: pulsing && !reduceMotion)
            Text(text)
                .font(.footnote.italic())
                .foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// A small grey detail with an icon, as in the reference's "GPS · LTE".
struct DetailTag: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.italic())
            .foregroundStyle(Palette.secondary)
            .labelStyle(.titleAndIcon)
            .imageScale(.small)
    }
}

// MARK: - Appearance

/// The app's appearance (Miguel, Dec 20 2026): follow the iPhone, or always light or always dark.
/// Set on the app's windows, so every screen, sheet and system control follows it at once.
nonisolated enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    static let storageKey = "appTheme"
    var id: Self { self }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    /// The choice saved in Settings.
    static var stored: AppTheme {
        UserDefaults.standard.string(forKey: storageKey).flatMap(AppTheme.init(rawValue:)) ?? .system
    }

    @MainActor
    func apply() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = interfaceStyle
            }
        }
    }
}
