import SwiftUI

/// Where the hiker button on Home leads (Miguel, Dec 20 2026): every part of the app other than
/// recording, in one place, so the map keeps a single button instead of a rail of four.
enum HubDestination: Hashable {
    case trails, history, stats, settings
}

/// The Hiker Hub: a short sheet over the map with one large card per part of the app. Each card
/// says what's there right now, so the hub is useful at a glance and not only a menu. Choosing one
/// closes the hub and opens that screen as its own sheet, as before.
struct HikerHubView: View {
    let sessionCount: Int
    let weekDistance: String
    let downloadedTrails: Int
    let units: UnitSystem
    let mapStyle: MapStyleSetting
    let onChoose: (HubDestination) -> Void

    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Hiker Hub")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Palette.primary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.secondary)
                        .frame(width: 30, height: 30)
                        .background(Palette.secondary.opacity(0.14), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Close")
            }

            LazyVGrid(columns: columns, spacing: 12) {
                HubCard(title: "Trails & Parks", detail: trailsDetail,
                        systemImage: "signpost.right.and.left") { onChoose(.trails) }
                HubCard(title: "History", detail: historyDetail,
                        systemImage: "clock.arrow.circlepath") { onChoose(.history) }
                HubCard(title: "Stats", detail: "This week · \(weekDistance)",
                        systemImage: "chart.bar") { onChoose(.stats) }
                HubCard(title: "Settings", detail: "\(units.title) · \(mapStyle.title) map",
                        systemImage: "gearshape") { onChoose(.settings) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .topoBackground(opacity: 0.25)
        .presentationDetents([.height(420)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private var trailsDetail: String {
        downloadedTrails == 0 ? "Find trails near you" : "Nearby · \(downloadedTrails) downloaded"
    }

    private var historyDetail: String {
        switch sessionCount {
        case 0: "No hikes saved yet"
        case 1: "1 hike or walk"
        default: "\(sessionCount) hikes and walks"
        }
    }
}

/// One part of the app in the hub: icon, name and what's there now.
private struct HubCard: View {
    let title: String
    let detail: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 40, height: 40)
                    .background(Palette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Spacer(minLength: 14)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Palette.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(2, reservesSpace: true)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            .padding(14)
            .surface(radius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(HubCardStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
    }
}

/// A gentle press: the card dims and settles slightly, like a system button.
private struct HubCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
