import SwiftUI

struct CornerPiece: View {
    enum Style {
        case brushedSteel
        case rustyIron
        case rivetedSteel
        case gold
        case copperPatina
        case darkSteel
        case polishedSilver
        case hexSteel
        case bronze
        case braidedGold
        case lionShield
        case rubyFiligree

        var imageName: String {
            switch self {
            case .brushedSteel: "CornerBrushedSteel"
            case .rustyIron: "CornerRustyIron"
            case .rivetedSteel: "CornerRivetedSteel"
            case .gold: "CornerGold"
            case .copperPatina: "CornerCopperPatina"
            case .darkSteel: "CornerDarkSteel"
            case .polishedSilver: "CornerPolishedSilver"
            case .hexSteel: "CornerHexSteel"
            case .bronze: "CornerBronze"
            case .braidedGold: "CornerBraidedGold"
            case .lionShield: "CornerLionShield"
            case .rubyFiligree: "CornerRubyFiligree"
            }
        }
    }

    enum Corner {
        case topLeft
        case topRight
        case bottomRight
        case bottomLeft

        var rotation: Angle {
            switch self {
            case .topLeft: .degrees(0)
            case .topRight: .degrees(90)
            case .bottomRight: .degrees(180)
            case .bottomLeft: .degrees(270)
            }
        }

        var alignment: Alignment {
            switch self {
            case .topLeft: .topLeading
            case .topRight: .topTrailing
            case .bottomRight: .bottomTrailing
            case .bottomLeft: .bottomLeading
            }
        }
    }

    let style: Style
    let corner: Corner
    var size: CGFloat = 44

    var body: some View {
        Image(style.imageName)
            .resizable()
            .scaledToFit()
            .rotationEffect(corner.rotation)
            .frame(width: size, height: size)
    }
}
