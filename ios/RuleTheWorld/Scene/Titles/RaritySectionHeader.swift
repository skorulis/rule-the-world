import SwiftUI

struct RaritySectionHeader: View {
    let rarity: Rarity

    var body: some View {
        HStack(spacing: 10) {
            rule
            Image(systemName: "diamond.fill")
                .font(.caption)
                .foregroundStyle(rarity.color)
            Text(rarity.displayName)
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(Color(red: 1, green: 0.9, blue: 0.7))
                .fixedSize()
            rule
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rarity.displayName) titles")
    }

    private var rule: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [.clear, rarity.color.opacity(0.8), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(height: 2)
    }
}

#Preview {
    List {
        ForEach(Rarity.allCases.reversed(), id: \.self) { rarity in
            Section {
                Text("A title")
            } header: {
                RaritySectionHeader(rarity: rarity)
                    .textCase(nil)
            }
        }
    }
    .background(Color(red: 0.2, green: 0.12, blue: 0.13))
}
