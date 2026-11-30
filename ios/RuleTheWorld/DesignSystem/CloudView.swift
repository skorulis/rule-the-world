import SwiftUI

struct CloudView: View {
    var width: CGFloat = 64

    var body: some View {
        CloudShape()
            .fill(
                LinearGradient(
                    colors: [.white, Color(red: 0.84, green: 0.94, blue: 0.98)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: width, height: width * 0.45)
            .shadow(color: .white.opacity(0.25), radius: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct DriftingClouds: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false

    private struct Cloud {
        let width: CGFloat
        let horizontalPosition: CGFloat
        let verticalPosition: CGFloat
        let duration: TimeInterval
    }

    private let clouds: [Cloud] = [
        Cloud(width: 48, horizontalPosition: 0.18, verticalPosition: 0.23, duration: 90),
        Cloud(width: 52, horizontalPosition: 0.59, verticalPosition: 0.17, duration: 110),
        Cloud(width: 76, horizontalPosition: 0.94, verticalPosition: 0.37, duration: 80),
        Cloud(width: 44, horizontalPosition: 0.4, verticalPosition: 0.86, duration: 100),
    ]

    var body: some View {
        TimelineView(.animation(
            minimumInterval: 1.0 / 30,
            paused: reduceMotion || !isVisible || scenePhase != .active
        )) { context in
            GeometryReader { geometry in
                ZStack {
                    ForEach(clouds.indices, id: \.self) { index in
                        let cloud = clouds[index]
                        let progress = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: cloud.duration) / cloud.duration
                        let phase = (cloud.horizontalPosition + CGFloat(progress)).truncatingRemainder(dividingBy: 1)
                        CloudView(width: cloud.width)
                            .position(
                                x: phase * (geometry.size.width + cloud.width) - cloud.width / 2,
                                y: geometry.size.height * cloud.verticalPosition
                            )
                    }
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
    }
}

private struct CloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ horizontal: CGFloat, _ vertical: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * horizontal, y: rect.minY + rect.height * vertical)
        }
        return Path { path in
            path.move(to: point(0.16, 0.94))
            path.addCurve(to: point(0.22, 0.42), control1: point(-0.08, 0.94), control2: point(0, 0.3))
            path.addCurve(to: point(0.7, 0.4), control1: point(0.24, -0.12), control2: point(0.66, -0.12))
            path.addCurve(to: point(0.86, 0.53), control1: point(0.79, 0.29), control2: point(0.88, 0.36))
            path.addCurve(to: point(0.86, 0.94), control1: point(1.05, 0.47), control2: point(1.08, 0.94))
            path.closeSubpath()
        }
    }
}

#Preview {
    DriftingClouds()
        .frame(height: 180)
        .background(Color.cyan)
}
