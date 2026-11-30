import SwiftUI

enum ParchmentPanelStyle {
    case metal
    case rarity(Rarity?)
    case thin(borderColor: Color)

    var borderWidth: CGFloat {
        switch self {
        case .metal, .rarity: 8
        case .thin: 2
        }
    }
}

enum ParchmentPalette {
    static let colors: [Color] = [
        Color(red: 0.76, green: 0.55, blue: 0.31),
        Color(red: 0.98, green: 0.88, blue: 0.64),
        Color(red: 0.94, green: 0.81, blue: 0.55),
        Color(red: 0.74, green: 0.52, blue: 0.3)
    ]
}

struct ParchmentPanel<Content: View>: View {
    private let contentInsets: EdgeInsets
    private let content: Content
    private let style: ParchmentPanelStyle

    init(
        style: ParchmentPanelStyle = .metal,
        contentInsets: EdgeInsets = EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20),
        @ViewBuilder content: () -> Content
    ) {
        self.style = style
        self.contentInsets = contentInsets
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .padding(contentInsets)
        .padding(style.borderWidth)
        .background {
            background
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .metal:
            ParchmentPanelBackground(borderWidth: style.borderWidth)
        case let .rarity(rarity):
            ParchmentPanelBackground(borderWidth: style.borderWidth, rarity: rarity, compact: true)
        case let .thin(borderColor):
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: ParchmentPalette.colors, startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: style.borderWidth)
                }
        }
    }
}

private struct ParchmentPanelBackground: View {
    let borderWidth: CGFloat
    private let ink = Color(red: 0.18, green: 0.13, blue: 0.12)
    var rarity: Rarity? = nil
    var compact = false

    private var cornerStyle: CornerPiece.Style {
        switch rarity {
        case .none, .common: .brushedSteel
        case .rare: .polishedSilver
        case .epic: .braidedGold
        case .legendary: .lionShield
        case .mythic: .rubyFiligree
        }
    }

    private var steel: Color {
        switch rarity {
        case .none, .common: Color(red: 0.52, green: 0.49, blue: 0.46)
        case .rare: Color(red: 0.61, green: 0.67, blue: 0.72)
        case .epic: Color(red: 0.65, green: 0.47, blue: 0.18)
        case .legendary: Color(red: 0.62, green: 0.34, blue: 0.16)
        case .mythic: Color(red: 0.33, green: 0.20, blue: 0.14)
        }
    }

    private var steelHighlight: Color {
        switch rarity {
        case .none, .common: Color(red: 0.78, green: 0.75, blue: 0.67)
        case .rare: Color(red: 0.91, green: 0.94, blue: 0.97)
        case .epic, .legendary, .mythic: Color(red: 0.98, green: 0.83, blue: 0.45)
        }
    }

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            let frame = Path(roundedRect: rect, cornerRadius: 8)
            var shadow = context
            shadow.translateBy(x: 0, y: 5)
            shadow.fill(frame, with: .color(ink))
            context.fill(frame, with: .linearGradient(
                Gradient(colors: [steelHighlight, steel, ink, steel]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)
            ))
            context.stroke(frame, with: .color(ink), lineWidth: 3)
            context.stroke(
                Path(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerRadius: 5),
                with: .color(steelHighlight.opacity(0.8)), lineWidth: 1.5
            )

            let paperRect = CGRect(origin: .zero, size: size).insetBy(dx: borderWidth, dy: borderWidth)
            let paper = paperPath(in: paperRect)
            context.fill(paper, with: .linearGradient(
                Gradient(colors: ParchmentPalette.colors),
                startPoint: CGPoint(x: 0, y: paperRect.minY),
                endPoint: CGPoint(x: 0, y: paperRect.maxY)
            ))
            context.fill(paper, with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.94, blue: 0.75).opacity(0.75), .clear]),
                center: CGPoint(x: paperRect.midX, y: paperRect.midY),
                startRadius: 0, endRadius: max(paperRect.width, paperRect.height) * 0.65
            ))
            context.stroke(paper, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            context.stroke(
                paper, with: .color(Color.brown.opacity(0.25)),
                style: StrokeStyle(lineWidth: 7, lineJoin: .round)
            )
        }
        .overlay {
            ZStack {
                ForEach([CornerPiece.Corner.topLeft, .topRight, .bottomRight, .bottomLeft], id: \.self) { corner in
                    CornerPiece(style: cornerStyle, corner: corner, size: compact ? 28 : 44)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
                }
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 5, y: 4)
    }

    private func paperPath(in rect: CGRect) -> Path {
        let notch: CGFloat = 5
        return Path { path in
            path.move(to: CGPoint(x: rect.minX + notch, y: rect.minY))
            path.addLines([
                CGPoint(x: rect.maxX - notch * 2, y: rect.minY + 1),
                CGPoint(x: rect.maxX - notch, y: rect.minY + notch),
                CGPoint(x: rect.maxX, y: rect.minY + notch),
                CGPoint(x: rect.maxX - 1, y: rect.midY - notch),
                CGPoint(x: rect.maxX - notch, y: rect.midY),
                CGPoint(x: rect.maxX, y: rect.midY + notch),
                CGPoint(x: rect.maxX - 2, y: rect.maxY - notch),
                CGPoint(x: rect.maxX - notch * 2, y: rect.maxY),
                CGPoint(x: rect.minX + notch, y: rect.maxY - 1),
                CGPoint(x: rect.minX, y: rect.maxY - notch * 2),
                CGPoint(x: rect.minX + 2, y: rect.midY + notch),
                CGPoint(x: rect.minX + notch, y: rect.midY),
                CGPoint(x: rect.minX, y: rect.midY - notch),
                CGPoint(x: rect.minX + 1, y: rect.minY + notch)
            ])
            path.closeSubpath()
        }
    }

}

extension View {
    func rarityParchmentPanel(
        rarity: Rarity?,
        accent: Color? = nil,
        prominent: Bool? = nil
    ) -> some View {
        let strongGlow = prominent ?? rarity.map { $0 >= .epic } ?? false
        return ParchmentPanel(
            style: .rarity(rarity),
            contentInsets: EdgeInsets(top: 16, leading: 16, bottom: 18, trailing: 16)
        ) {
            self
        }
        .shadow(
            color: (accent ?? rarity?.color ?? .secondary).opacity(strongGlow ? 0.6 : 0.35),
            radius: strongGlow ? 12 : 8
        )
    }
}

#Preview("Rarity panels") {
    ScrollView {
        VStack(spacing: 16) {
            ForEach(Rarity.allCases, id: \.self) { rarity in
                Text(rarity.displayName)
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .rarityParchmentPanel(rarity: rarity)
            }
            Text("Unknown rarity")
                .frame(maxWidth: .infinity, alignment: .leading)
                .rarityParchmentPanel(rarity: nil)
        }
        .padding(20)
    }
    .background(Color(red: 0.2, green: 0.12, blue: 0.13))
    .environment(\.colorScheme, .light)
}

#Preview {
    VStack(spacing: 24) {
        ParchmentPanel {
            VStack(spacing: 16) {
                Text("Your next adventure").font(.title2.bold())
                Text("A reusable panel that grows with its content.")
                Button("Continue") { }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
        }
        ParchmentPanel {
            Text("A smaller panel")
        }
        ParchmentPanel(style: .thin(borderColor: Rarity.legendary.color)) {
            Text("A compact parchment panel")
                .foregroundStyle(Color(red: 0.18, green: 0.13, blue: 0.12))
        }
    }
    .padding(24)
    .frame(maxHeight: .infinity)
    .background(.blue.gradient)
}
