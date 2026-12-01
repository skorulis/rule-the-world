import SwiftUI

struct TitledParchmentPanel<Content: View>: View {
    private let title: LocalizedStringKey
    private let content: Content
    private let ink = Color(red: 0.18, green: 0.1, blue: 0.06)

    @ScaledMetric(relativeTo: .title2) private var ribbonHeight: CGFloat = 24

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    ribbon
                    Text(title)
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                        .accessibilityAddTraits(.isHeader)
                    ribbon
                        .scaleEffect(x: -1)
                }
                .padding(.horizontal, 16)
                TitleDivider()
                    .frame(maxWidth: 220)
            }
            content
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .background {
            TitledParchmentBackground()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var ribbon: some View {
        Image("TitleRibbon")
            .resizable()
            .scaledToFit()
            .frame(height: ribbonHeight)
            .accessibilityHidden(true)
    }
}

private struct TitleDivider: View {
    private let color = Color(red: 0.45, green: 0.27, blue: 0.13)

    var body: some View {
        Canvas { context, size in
            let midY = size.height / 2
            let diamond: CGFloat = 4
            var line = Path()
            line.move(to: CGPoint(x: 0, y: midY))
            line.addLine(to: CGPoint(x: size.width, y: midY))
            context.stroke(line, with: .linearGradient(
                Gradient(stops: [
                    .init(color: color.opacity(0), location: 0),
                    .init(color: color, location: 0.4),
                    .init(color: color, location: 0.6),
                    .init(color: color.opacity(0), location: 1),
                ]),
                startPoint: CGPoint(x: 0, y: midY),
                endPoint: CGPoint(x: size.width, y: midY)
            ), lineWidth: 1.5)
            let center = CGPoint(x: size.width / 2, y: midY)
            let shape = Path { path in
                path.addLines([
                    CGPoint(x: center.x, y: center.y - diamond),
                    CGPoint(x: center.x + diamond * 1.5, y: center.y),
                    CGPoint(x: center.x, y: center.y + diamond),
                    CGPoint(x: center.x - diamond * 1.5, y: center.y),
                ])
                path.closeSubpath()
            }
            context.fill(shape, with: .color(color))
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

private struct TitledParchmentBackground: View {
    var body: some View {
        TornParchmentShape()
            .fill(LinearGradient(colors: ParchmentPalette.colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                RadialGradient(
                    colors: [Color(red: 1, green: 0.95, blue: 0.78).opacity(0.7), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: 250
                )
                .clipShape(TornParchmentShape())
            }
            .overlay {
                TornParchmentShape()
                    .stroke(Color.brown.opacity(0.25), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
                    .clipShape(TornParchmentShape())
            }
            .overlay {
                TornParchmentShape()
                    .stroke(.black, style: StrokeStyle(lineWidth: 4, lineJoin: .round))
            }
            .overlay {
                ZStack {
                    ForEach([CornerPiece.Corner.topLeft, .topRight], id: \.self) { corner in
                        CornerPiece(style: .hexSteel, corner: corner, size: 36)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
                    }
                }
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.3), radius: 3, y: 4)
    }
}

private struct TornParchmentShape: Shape {
    func path(in rect: CGRect) -> Path {
        let paper = rect.insetBy(dx: 5, dy: 5)
        let notch: CGFloat = 4
        let curl = min(5, paper.width * 0.015)
        return Path { path in
            path.move(to: CGPoint(x: paper.minX + 2, y: paper.minY + 1))
            path.addQuadCurve(
                to: CGPoint(x: paper.maxX - 1, y: paper.minY + 2),
                control: CGPoint(x: paper.midX, y: paper.minY + curl)
            )
            path.addQuadCurve(
                to: CGPoint(x: paper.maxX - 1, y: paper.midY - notch),
                control: CGPoint(x: paper.maxX - curl, y: paper.minY + paper.height * 0.3)
            )
            path.addLine(to: CGPoint(x: paper.maxX - notch, y: paper.midY))
            path.addLine(to: CGPoint(x: paper.maxX, y: paper.midY + notch))
            path.addQuadCurve(
                to: CGPoint(x: paper.maxX - 2, y: paper.maxY - 8),
                control: CGPoint(x: paper.maxX - curl, y: paper.minY + paper.height * 0.78)
            )
            path.addQuadCurve(to: CGPoint(x: paper.maxX - 10, y: paper.maxY - 2),
                              control: CGPoint(x: paper.maxX, y: paper.maxY))
            path.addQuadCurve(
                to: CGPoint(x: paper.midX + notch, y: paper.maxY - 1),
                control: CGPoint(x: paper.minX + paper.width * 0.75, y: paper.maxY - curl)
            )
            path.addLine(to: CGPoint(x: paper.midX, y: paper.maxY - notch))
            path.addLine(to: CGPoint(x: paper.midX - notch, y: paper.maxY))
            path.addQuadCurve(
                to: CGPoint(x: paper.minX + 10, y: paper.maxY - 2),
                control: CGPoint(x: paper.minX + paper.width * 0.25, y: paper.maxY - curl)
            )
            path.addQuadCurve(to: CGPoint(x: paper.minX + 1, y: paper.maxY - 9),
                              control: CGPoint(x: paper.minX, y: paper.maxY))
            path.addQuadCurve(
                to: CGPoint(x: paper.minX + 2, y: paper.midY + notch),
                control: CGPoint(x: paper.minX + curl, y: paper.minY + paper.height * 0.75)
            )
            path.addLine(to: CGPoint(x: paper.minX + notch, y: paper.midY))
            path.addLine(to: CGPoint(x: paper.minX, y: paper.midY - notch))
            path.addQuadCurve(
                to: CGPoint(x: paper.minX + 2, y: paper.minY + 1),
                control: CGPoint(x: paper.minX + curl, y: paper.minY + paper.height * 0.3)
            )
            path.closeSubpath()
        }
    }
}

#Preview {
    TitledParchmentPanel("Daily rewards") {
        VStack(spacing: 12) {
            Button("Open common box") {}
            Button("Collect daily stipend") {}
        }
        .buttonStyle(GoldButtonStyle(fillsWidth: true))
    }
    .padding(20)
    .frame(maxHeight: .infinity)
    .background(Color(red: 0.2, green: 0.12, blue: 0.13))
}

#Preview("Long title and large text") {
    ScrollView {
        TitledParchmentPanel("Rewards for your next daily adventure") {
            Text("A parchment panel that grows with its title and content.")
        }
        .padding(20)
    }
    .environment(\.dynamicTypeSize, .accessibility1)
    .background(Color(red: 0.2, green: 0.12, blue: 0.13))
}
