import SwiftUI

enum HexBadgeSize {
    case regular
    case small

    var badgeWidth: CGFloat {
        switch self {
        case .regular: 64
        case .small: 40
        }
    }

    var fontSize: CGFloat {
        switch self {
        case .regular: 32
        case .small: 19
        }
    }
}

struct HexBadge<Content: View>: View {
    typealias Size = HexBadgeSize

    var color: Color = .blue
    var size: Size = .regular
    /// Extra horizontal stretch for wide content (e.g. multi-digit values).
    var widthScale: CGFloat = 1
    let content: (CGFloat) -> Content

    init(
        color: Color = .blue,
        size: Size = .regular,
        widthScale: CGFloat = 1,
        @ViewBuilder content: @escaping (CGFloat) -> Content
    ) {
        self.color = color
        self.size = size
        self.widthScale = widthScale
        self.content = content
    }

    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        let width = size.badgeWidth * scale * widthScale
        let ink = Color(red: 0.1, green: 0.12, blue: 0.16)
        let depth = width * 0.07

        ZStack {
            HexBadgeShape()
                .fill(LinearGradient(colors: [color, ink], startPoint: .top, endPoint: .bottom))
                .overlay {
                    HexBadgeShape()
                        .stroke(ink, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                }
                .offset(x: width * 0.015, y: depth)
                .accessibilityHidden(true)
            badgeFace(ink: ink)
                .accessibilityHidden(true)

            content(width)
        }
        .frame(width: width, height: width * 1.15)
        .padding(.bottom, depth)
        .compositingGroup()
        .shadow(color: ink.opacity(0.4), radius: 1, y: 3)
    }

    private func badgeFace(ink: Color) -> some View {
        ZStack {
            HexBadgeShape()
                .fill(LinearGradient(
                    colors: [.white, color, ink],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            HexBadgeShape()
                .stroke(ink, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            HexBadgeShape()
                .stroke(.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                .scaleEffect(0.92)
            HexBadgeShape()
                .fill(LinearGradient(colors: [ink, color], startPoint: .topLeading, endPoint: .bottomTrailing))
                .scaleEffect(0.84)
            HexBadgeShape()
                .fill(LinearGradient(
                    colors: [color, color, ink],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay {
                    LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center)
                        .clipShape(HexBadgeShape())
                }
                .scaleEffect(0.74)
            HexBadgeShape()
                .stroke(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
                .scaleEffect(0.74)
        }
    }
}

struct HexNumber: View {
    typealias Size = HexBadgeSize

    let value: Int
    var color: Color = .blue
    var size: Size = .regular

    init(_ value: Int, color: Color = .blue, size: Size = .regular) {
        self.value = value
        self.color = color
        self.size = size
    }

    var body: some View {
        let text = value.hexAbbreviated
        HexBadge(color: color, size: size, widthScale: min(2, max(1, CGFloat(text.count) / 4))) { width in
            LargeValueText(text, color: .white, size: size.fontSize)
                .lineLimit(1)
                .minimumScaleFactor(0.25)
                .padding(.horizontal, width * 0.17)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(value.formatted()))
    }
}

extension Int {
    /// Compact label for badge values over 999: 1000 → "1K", 1500 → "1.5K",
    /// 99_500 → "99K", 200_000 → "200K". Keeps 2 significant digits where
    /// possible, falling back to 3 digits for values ≥ 100 of a suffix.
    var hexAbbreviated: String {
        let suffixes = ["K", "M", "B", "T"]
        var scaled = Double(self)
        var tier = -1
        while abs(scaled) >= 1000, tier < suffixes.count - 1 {
            scaled /= 1000
            tier += 1
        }
        guard tier >= 0 else { return formatted() }

        // 2 significant digits: one decimal below 10, whole number at 10+
        var rounded = abs(scaled) < 10 ? (scaled * 10).rounded() / 10 : scaled.rounded()
        if abs(rounded) >= 1000, tier < suffixes.count - 1 {
            rounded /= 1000
            tier += 1
        }
        let text = rounded.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(rounded))
            : String(format: "%.1f", rounded)
        return text + suffixes[tier]
    }
}

struct HexSymbol: View {
    typealias Size = HexBadgeSize

    let systemName: String
    var color: Color = .blue
    var size: Size = .regular

    init(_ systemName: String, color: Color = .blue, size: Size = .regular) {
        self.systemName = systemName
        self.color = color
        self.size = size
    }

    var body: some View {
        HexBadge(color: color, size: size) { _ in
            Image(systemName: systemName)
                .font(.system(size: size.fontSize * 0.8, weight: .bold))
                .foregroundStyle(.white)
        }
    }
}

extension Color {
    /// Green used for "hexes visited" stats (profile card, title rows).
    static let hexVisited = Color(red: 0.25, green: 0.65, blue: 0.3)
    /// Blue used for "hexes owned" stats (profile card, title rows), matching `HexState.owned` on the map.
    static let hexOwned = Color.blue
}

private struct HexBadgeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let badge = rect.insetBy(dx: 2, dy: 2)
        let corners = [
            CGPoint(x: badge.midX, y: badge.minY),
            CGPoint(x: badge.maxX, y: badge.minY + badge.height * 0.25),
            CGPoint(x: badge.maxX, y: badge.minY + badge.height * 0.75),
            CGPoint(x: badge.midX, y: badge.maxY),
            CGPoint(x: badge.minX, y: badge.minY + badge.height * 0.75),
            CGPoint(x: badge.minX, y: badge.minY + badge.height * 0.25),
        ]
        let rounding: CGFloat = 0.1
        return Path { path in
            for index in corners.indices {
                let corner = corners[index]
                let previous = corners[(index + corners.count - 1) % corners.count]
                let next = corners[(index + 1) % corners.count]
                let entry = CGPoint(
                    x: corner.x + (previous.x - corner.x) * rounding,
                    y: corner.y + (previous.y - corner.y) * rounding
                )
                let exit = CGPoint(
                    x: corner.x + (next.x - corner.x) * rounding,
                    y: corner.y + (next.y - corner.y) * rounding
                )
                if index == 0 {
                    path.move(to: entry)
                } else {
                    path.addLine(to: entry)
                }
                path.addQuadCurve(to: exit, control: corner)
            }
            path.closeSubpath()
        }
    }
}

#Preview {
    TitledParchmentPanel("Stats") {
        HStack(spacing: 16) {
            HexNumber(30, color: .hexVisited)
            HexNumber(24, color: .hexOwned)
            HexNumber(0, color: .hexVisited)
        }
    }
    .padding(20)
    .frame(maxHeight: .infinity)
    .background(Color(red: 0.2, green: 0.12, blue: 0.13))
}

#Preview("Symbols") {
    HStack(spacing: 12) {
        HexSymbol("flag.fill", color: .hexOwned, size: .small)
        HexSymbol("figure.walk", color: .hexVisited, size: .small)
        HexSymbol("flag.fill", color: .gray, size: .small)
    }
    .padding(20)
    .background(LinearGradient(colors: ParchmentPalette.colors, startPoint: .top, endPoint: .bottom))
}

#Preview("Small") {
    HStack(spacing: 12) {
        HexNumber(23, color: .hexVisited, size: .small)
        HexNumber(17, color: .hexOwned, size: .small)
        HexNumber(1_234_567, color: .hexVisited, size: .small)
    }
    .padding(20)
    .background(LinearGradient(colors: ParchmentPalette.colors, startPoint: .top, endPoint: .bottom))
}

#Preview("Large values") {
    VStack(spacing: 16) {
        HexNumber(1_234, color: .hexVisited)
        HexNumber(99_500, color: .hexOwned)
        HexNumber(1_234_567, color: .hexVisited)
    }
    .padding(20)
    .background(Color(red: 0.98, green: 0.88, blue: 0.64))
}
