import SwiftUI

/// A round Stop button that must be held, so a session is never ended by an accidental tap.
/// A ring fills around it while the finger stays down; lifting early cancels.
/// VoiceOver users get a regular "Finish" action, since a double-tap is already deliberate.
struct HoldToFinishButton: View {
    var holdDuration: Double = 1.2
    var size: CGFloat = 52
    /// Called when the finger goes down (true) or comes up (false).
    var onHoldChange: (Bool) -> Void = { _ in }
    /// Called when the finger lifts before the hold is complete, for example to show a hint.
    var onReleasedEarly: () -> Void = {}
    let action: () -> Void

    @State private var progress: Double = 0
    @State private var isHolding = false
    @State private var finished = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(Palette.alert.opacity(isHolding ? 0.85 : 1))
            Image(systemName: "stop.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .scaleEffect(isHolding && !reduceMotion ? 0.88 : 1)
            // The ring that fills while holding.
            Circle()
                .stroke(.white.opacity(isHolding ? 0.18 : 0), lineWidth: 3)
                .padding(-6)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Palette.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(-6)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: holdDuration, maximumDistance: 40) {
            finished = true
            progress = 1
            isHolding = false
            action()
        } onPressingChanged: { pressing in
            isHolding = pressing
            onHoldChange(pressing)
            if pressing {
                finished = false
                withAnimation(reduceMotion ? nil : .linear(duration: holdDuration)) { progress = 1 }
            } else {
                if !finished { onReleasedEarly() }
                withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
            }
        }
        .animation(.easeOut(duration: 0.15), value: isHolding)
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: TourDriver.shared.holdRing) { _, value in
            isHolding = value > 0
            progress = value
        }
        #endif
        .sensoryFeedback(.impact(weight: .light), trigger: isHolding) { _, new in new }
        .accessibilityElement()
        .accessibilityLabel("Finish")
        .accessibilityHint("Press and hold to end the session and see the summary.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}
