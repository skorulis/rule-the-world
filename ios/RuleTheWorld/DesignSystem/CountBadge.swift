import SwiftUI

struct CountBadge: View {
    let count: Int
    @ScaledMetric(relativeTo: .caption2) private var diameter: CGFloat = 20

    var body: some View {
        if count > 0 {
            Text(count.formatted())
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .frame(minWidth: diameter, minHeight: diameter)
                .background(.red, in: Capsule())
                .overlay { Capsule().strokeBorder(.white, lineWidth: 1.5) }
                .fixedSize()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    func countBadge(_ count: Int) -> some View {
        overlay(alignment: .topTrailing) {
            CountBadge(count: count)
                .alignmentGuide(.trailing) { $0.width * 0.8 }
                .alignmentGuide(.top) { $0.height * 0.2 }
        }
    }
}

#Preview {
    HStack(spacing: 24) {
        ForEach([0, 1, 4, 12, 123], id: \.self) { count in
            HexSymbol("checklist", color: .orange, size: .small)
                .countBadge(count)
        }
    }
    .padding(32)
}
