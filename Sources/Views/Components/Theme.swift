import SwiftUI
import UIKit

// Shared look: near-black in dark mode where no map is shown, calm cards,
// small uppercase labels above large numbers with tabular digits.

extension Color {
    /// Screen background where the map is not shown: near-black in dark mode, system grouped grey in light.
    static let appBackground = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x0A / 255, green: 0x0B / 255, blue: 0x0D / 255, alpha: 1)
            : .systemGroupedBackground
    })

    /// Cards and list rows on `appBackground`.
    static let cardBackground = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x17 / 255, green: 0x19 / 255, blue: 0x1D / 255, alpha: 1)
            : .secondarySystemGroupedBackground
    })
}

extension UIColor {
    /// The app's accent (green), for MapKit drawing.
    static let appAccent = UIColor(named: "AccentColor") ?? .systemGreen
}

/// A small uppercase label, used above values and as a group heading.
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
            Text(text.uppercased())
                .tracking(0.6)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
        .lineLimit(1)
    }
}

/// A formatted value with its numbers large and its units small: "5.53 km", "1 h 8 min", "12:30 /km".
struct MetricText: View {
    let value: String
    var size: CGFloat = 26

    init(_ value: String, size: CGFloat = 26) {
        self.value = value
        self.size = size
    }

    var body: some View {
        let parts = value.split(separator: " ").map(String.init)
        parts.enumerated().reduce(Text("")) { text, item in
            let (index, part) = item
            let isNumber = part.first.map { $0.isNumber || $0 == "–" || $0 == "-" } ?? false
            let piece = isNumber
                ? Text(part).font(.system(size: size, weight: .bold).monospacedDigit())
                : Text(part).font(.system(size: size * 0.55, weight: .semibold)).foregroundStyle(.secondary)
            return index == 0 ? piece : Text("\(text)\(Text(" ").font(.system(size: size * 0.4)))\(piece)")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// A card with one value and a short label above it.
struct MetricCard: View {
    let label: String
    let value: String
    var systemImage: String?
    /// Only for meaning, for example red for heart rate.
    var tint: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            EyebrowLabel(label, systemImage: systemImage, color: tint)
            MetricText(value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A heading and a two-column grid of cards.
struct MetricGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            EyebrowLabel(title)
                .padding(.leading, 4)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                content
            }
        }
    }
}
