import SwiftUI

/// A generated icon for the maneuver type, framed by a rarity-tinted ring.
/// Sources are hand-authored SVGs in ios/Icons, rasterized into the asset catalog.
struct ManeuverIcon: View {
    let type: ManeuverType
    let rarity: Rarity?
    var size: CGFloat = 56

    var body: some View {
        image
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .background {
                Circle()
                    .fill(color.opacity(0.3))
                    .padding(size * 0.1)
                    .blur(radius: size * 0.14)
            }
            .shadow(color: color.opacity(0.5), radius: 4)
            .accessibilityHidden(true)
    }

    private var image: Image {
        switch type {
        case .infiltrate: Image("ManeuverInfiltrate")
        case .defend: Image("ManeuverFortification")
        case .explore: Image("ManeuverExploration")
        case .attack: Image("ManeuverAttack")
        }
    }

    private var color: Color { rarity?.color ?? .secondary }
}
