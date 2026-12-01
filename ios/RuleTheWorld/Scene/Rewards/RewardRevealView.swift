import SwiftUI

enum RewardRevealPhase {
    case opening
    case revealed
}

/// Full-screen reward ceremony. The `opening` phase loops a pulsing,
/// wiggling container so the animation starts the moment the user taps and
/// masks the server round trip; `revealed` bursts the container off-screen
/// with a flash and confetti before the reward card springs in.
struct RewardRevealView<Card: View>: View {
    let phase: RewardRevealPhase
    let accent: Color
    let box: Image
    let openBox: Image?
    var onDone: () -> Void
    @ViewBuilder var card: () -> Card

    init(
        phase: RewardRevealPhase,
        accent: Color,
        box: Image,
        openBox: Image? = nil,
        onDone: @escaping () -> Void,
        @ViewBuilder card: @escaping () -> Card
    ) {
        self.phase = phase
        self.accent = accent
        self.box = box
        self.openBox = openBox
        self.onDone = onDone
        self.card = card
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.35))
            Circle()
                .fill(
                    RadialGradient(
                        colors: [accent.opacity(0.35), .clear],
                        center: .center, startRadius: 0, endRadius: 300
                    )
                )
                .frame(width: 600, height: 600)
            switch phase {
            case .opening:
                OpeningCrate(accent: accent, box: box)
                    .transition(.opacity)
            case .revealed:
                RevealedReward(accent: accent, box: box, openBox: openBox, onDone: onDone, card: card)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .interactiveDismissDisabled(phase == .opening)
        .sensoryFeedback(.success, trigger: phase) { $1 == .revealed }
    }
}

/// Pulsing container shown while the reward request is in flight.
private struct OpeningCrate: View {
    let accent: Color
    let box: Image
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [accent.opacity(0.5), .clear],
                            center: .center, startRadius: 20, endRadius: 130
                        )
                    )
                    .frame(width: 260, height: 260)
                    .scaleEffect(pulse ? 1.1 : 0.9)
                box
                    .resizable()
                    .scaledToFit()
                    .frame(width: 150, height: 150)
                    .foregroundStyle(accent.gradient)
                    .rotationEffect(.degrees(pulse ? -5 : 5))
                    .scaleEffect(pulse ? 1.08 : 0.92)
            }
            Text("Opening…")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.3).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

/// The burst beat: the container swells, pops off-screen in a flash of
/// particles, then the reward card springs in over the accent glow.
private struct RevealedReward<Card: View>: View {
    let accent: Color
    let box: Image
    let openBox: Image?
    var onDone: () -> Void
    @ViewBuilder var card: () -> Card
    @State private var swell = false
    @State private var burst = false
    @State private var openDrift = false
    @State private var show = false

    var body: some View {
        VStack(spacing: 32) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [accent.opacity(0.55), .clear],
                            center: .center, startRadius: 20, endRadius: 160
                        )
                    )
                    .frame(width: 320, height: 320)
                    .scaleEffect(show ? 1 : 0.3)
                    .opacity(show ? 1 : 0)
                Circle()
                    .fill(.white)
                    .frame(width: 220, height: 220)
                    .scaleEffect(burst ? 1.6 : 0.4)
                    .opacity(burst ? 0 : 1)
                    .blur(radius: 8)
                ConfettiBurst(accent: accent, burst: burst)
                card()
                    .scaleEffect(show ? 1 : 0.3)
                    .rotationEffect(.degrees(show ? 0 : -12))
                    .opacity(show ? 1 : 0)
                if let openBox {
                    openBox
                        .resizable()
                        .scaledToFit()
                        .frame(width: 150, height: 150)
                        .rotationEffect(.degrees(openDrift ? -8 : 0))
                        .scaleEffect(openDrift ? 1.5 : 1.35)
                        .offset(y: openDrift ? -20 : 0)
                        .opacity(burst && !openDrift ? 1 : 0)
                }
                box
                    .resizable()
                    .scaledToFit()
                    .frame(width: 150, height: 150)
                    .foregroundStyle(accent.gradient)
                    .rotationEffect(.degrees(swell ? 6 : 0))
                    .scaleEffect(burst ? 2.2 : (swell ? 1.35 : 1))
                    .opacity(burst ? 0 : 1)
            }
            Button("Collect", action: onDone)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(accent)
                .opacity(show ? 1 : 0)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: burst) { $1 }
        .onAppear {
            withAnimation(.easeIn(duration: 0.25)) { swell = true }
            Task {
                try? await Task.sleep(for: .seconds(0.3))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.35)) { burst = true }
                try? await Task.sleep(for: .seconds(0.15))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.7)) { openDrift = true }
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) {
                    show = true
                }
            }
        }
    }
}

/// A one-shot ring of particles flying outward from the reward.
private struct ConfettiBurst: View {
    let accent: Color
    var burst: Bool

    private static let colors: [Color] = [.white, .yellow, .orange, .pink, .mint]

    var body: some View {
        ZStack {
            ForEach(0..<20, id: \.self) { index in
                let angle = Double(index) * (2 * .pi / 20) + Double(index % 4) * 0.2
                Capsule()
                    .fill(index.isMultiple(of: 3) ? accent : Self.colors[index % Self.colors.count])
                    .frame(width: 5, height: 9)
                    .rotationEffect(.degrees(burst ? Double(index * 47 % 360) : 0))
                    .offset(
                        x: burst ? cos(angle) * (110 + Double(index * 13 % 40)) : 0,
                        y: burst ? sin(angle) * (110 + Double(index * 13 % 40)) : 0
                    )
                    .opacity(burst ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.8), value: burst)
    }
}

#Preview("Opening") {
    RewardRevealView(phase: .opening, accent: .gray, box: Image(systemName: "gift.fill")) {} card: {
        EmptyView()
    }
}

#Preview("Revealed") {
    RewardRevealView(phase: .revealed, accent: .blue, box: Image(systemName: "gift.fill")) {} card: {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 64))
            Text("Rare Revisit")
                .font(.title2.bold())
            Text("+2 score")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
