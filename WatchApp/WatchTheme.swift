import SwiftUI

/// The app's Woodland Green palette, as on the iPhone in dark mode. The Watch is always dark.
enum WatchPalette {
    static let background = Color(hex: 0x0B1514)
    static let card = Color(hex: 0x13211F)
    static let primary = Color(hex: 0xEDEED7)
    static let secondary = Color(hex: 0x8EA595)
    static let tertiary = Color(hex: 0x4F6659)
    static let accent = Color(hex: 0xA1AB74)
    /// Live data: the running time, the Recording dot.
    static let lime = Color(hex: 0xCFE39A)
    static let alert = Color(hex: 0xE5484D)
    static let caution = Color(hex: 0xE8A33D)
    static let edge = Color.white.opacity(0.10)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// A status chip, as on the iPhone: a glowing dot and an italic word on a tinted capsule.
struct WatchStatusChip: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .shadow(color: color.opacity(0.8), radius: 3)
            Text(text)
                .font(.caption2.italic())
                .foregroundStyle(color)
        }
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.45), lineWidth: 1))
    }
}

/// A round control with a label underneath, like the iPhone's Pause and Stop buttons.
struct WatchRoundButton: View {
    let title: String
    let systemImage: String
    let fill: Color
    let iconColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 58, height: 58)
                    .background(fill, in: Circle())
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(WatchPalette.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
