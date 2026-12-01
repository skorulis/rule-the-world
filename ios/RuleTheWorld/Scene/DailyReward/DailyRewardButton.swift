import SwiftUI

struct DailyRewardButton: View {
    @Bindable var model: DailyRewardViewModel
    var onClaimed: (DailyRewardResponse) -> Void = { _ in }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let isEnabled = model.isAvailable(at: context.date) && !model.isClaiming
            RewardActionRow(
                systemName: isEnabled ? "gift.fill" : "gift",
                text: buttonText(at: context.date),
                isEnabled: isEnabled,
                errorMessage: model.errorMessage,
                action: open
            )
        }
    }

    private func buttonText(at date: Date) -> String {
        if model.isClaiming {
            return "Opening…"
        } else if model.isAvailable(at: date) {
            return "Open Common Box"
        } else if let remaining = model.remaining(at: date) {
            return "Next box in \(remaining.formatted(.time(pattern: .hourMinuteSecond)))"
        } else {
            return "Daily box unavailable"
        }
    }

    private func open() {
        Task {
            guard let response = await model.open() else { return }
            onClaimed(response)
        }
    }
}
