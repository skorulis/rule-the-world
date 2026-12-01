import SwiftUI

struct WoodPlankBackground: View {
    private let ink = Color(red: 0.12, green: 0.06, blue: 0.04)
    private let light = Color(red: 0.42, green: 0.25, blue: 0.15)
    private let mid = Color(red: 0.32, green: 0.18, blue: 0.11)
    private let dark = Color(red: 0.22, green: 0.12, blue: 0.08)
    private let highlight = Color(red: 0.6, green: 0.4, blue: 0.24)
    private let widths: [CGFloat] = [84, 72, 90, 78, 70, 86]

    var body: some View {
        Canvas { context, size in
            var x: CGFloat = 0
            var index = 0
            while x < size.width {
                let width = widths[index % widths.count]
                drawPlank(in: CGRect(x: x, y: 0, width: width, height: size.height), index: index, context: context)
                x += width
                index += 1
            }
        }
        .background(dark)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawPlank(in rect: CGRect, index: Int, context: GraphicsContext) {
        let tone = [light, mid, light.opacity(0.9)][index % 3]
        context.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [dark, tone, mid, dark]),
            startPoint: CGPoint(x: rect.minX, y: 0),
            endPoint: CGPoint(x: rect.maxX, y: 0)
        ))

        var grainContext = context
        grainContext.clip(to: Path(rect))
        for line in 0..<5 {
            let seed = CGFloat((index * 7 + line * 13) % 17) / 17
            let baseX = rect.minX + rect.width * (0.15 + CGFloat(line) * 0.17)
            let wave = 3 + seed * 5
            let period = 140 + seed * 120
            var grain = Path()
            grain.move(to: CGPoint(x: baseX, y: 0))
            var y: CGFloat = 0
            var direction: CGFloat = seed > 0.5 ? 1 : -1
            while y < rect.height {
                grain.addQuadCurve(
                    to: CGPoint(x: baseX, y: y + period),
                    control: CGPoint(x: baseX + wave * direction, y: y + period / 2)
                )
                y += period
                direction *= -1
            }
            grainContext.stroke(grain, with: .color(ink.opacity(0.35)), lineWidth: 1)
        }

        if index % 2 == 0 {
            let knotY = rect.height * (0.2 + CGFloat((index * 37) % 60) / 100)
            let knot = CGRect(x: rect.midX - 6, y: knotY - 10, width: 12, height: 20)
            grainContext.fill(Path(ellipseIn: knot), with: .color(ink.opacity(0.4)))
            grainContext.stroke(
                Path(ellipseIn: knot.insetBy(dx: -4, dy: -7)),
                with: .color(ink.opacity(0.25)), lineWidth: 1
            )
        }

        let bevel = CGRect(x: rect.minX, y: 0, width: 1, height: rect.height)
        let seam = CGRect(x: rect.maxX - 3, y: 0, width: 3, height: rect.height)
        context.fill(Path(bevel), with: .color(highlight.opacity(0.5)))
        context.fill(Path(seam), with: .color(ink))
    }
}

#Preview {
    WoodPlankBackground()
        .ignoresSafeArea()
}
