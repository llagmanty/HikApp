import SwiftUI

/// A Finish button that must be held, so a session is never ended by an accidental tap.
/// A ring fills while the finger stays down; lifting early cancels.
/// VoiceOver users get a regular "Finish" action, since a double-tap is already deliberate.
struct HoldToFinishButton: View {
    var holdDuration: Double = 1.2
    let action: () -> Void

    @State private var progress: Double = 0
    @State private var isHolding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Capsule()
                .fill(Palette.alert.opacity(isHolding ? 0.85 : 1))
            GeometryReader { geo in
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: geo.size.width * progress)
            }
            .clipShape(Capsule())
            Label(isHolding ? "Keep holding" : "Hold to finish", systemImage: "stop.fill")
                .font(.subheadline.weight(.semibold))
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.white)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: holdDuration, maximumDistance: 40) {
            progress = 1
            isHolding = false
            action()
        } onPressingChanged: { pressing in
            isHolding = pressing
            if pressing {
                withAnimation(reduceMotion ? nil : .linear(duration: holdDuration)) { progress = 1 }
            } else {
                withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isHolding) { _, new in new }
        .accessibilityElement()
        .accessibilityLabel("Finish")
        .accessibilityHint("Ends the session and shows the summary.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}
