import Knit
import SwiftUI

struct DailyQuestsView: View {
    @State var model: DailyQuestsViewModel
    @State private var isVisible = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        StandardListLayout("Daily Rewards") {
            Section {
                TitledParchmentPanel("Daily rewards") {
                    VStack(spacing: 16) {
                        DailyRewardButton(model: model.dailyReward) { _ in
                            Task { await model.rewardClaimed() }
                        }
                        StipendButton(model: model.stipend) { response in
                            Task { await model.stipendCollected(response) }
                        }
                        if let error = model.rewardsErrorMessage {
                            Text(error)
                            Button("Retry") { Task { await model.loadRewards() } }
                                .buttonStyle(GoldButtonStyle(size: .compact))
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            Section {
                TitledParchmentPanel("Today's adventure") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Walk or use maneuvers to complete your quests.")
                            .font(.headline)
                        Text("Each tile counts once per day. "
                             + "New tiles are tiles you've never visited or affected with a maneuver.")
                        Text("Progress updates after sync. Claim your coins before the daily reset!")
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            if let remaining = model.remaining(at: context.date) {
                                Text("Resets in \(remaining.formatted(.time(pattern: .hourMinuteSecond)))")
                                    .font(.footnote.monospacedDigit())
                            }
                        }
                    }
                    .font(.subheadline)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            if model.isLoading || model.isSyncing {
                ProgressView(model.isSyncing ? "Syncing visits…" : "Loading quests…")
            }
            if let error = model.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error)
                    Button("Retry") { Task { await model.load() } }
                        .buttonStyle(GoldButtonStyle(size: .compact))
                }
            }
            ForEach(model.quests) { quest in
                DailyQuestCard(
                    quest: quest,
                    canClaim: model.isCurrentAccount && !model.hasExpired && model.claimingID == nil,
                    isClaiming: model.claimingID == quest.id
                ) {
                    Task { await model.claim(quest) }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .refreshable {
            async let quests: () = model.load()
            async let rewards: () = model.loadRewards()
            _ = await (quests, rewards)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await model.loadRewards()
        }
        .overlay {
            if model.dailyReward.revealPhase != nil && model.isCurrentAccount {
                RewardRevealView(
                    phase: model.dailyReward.revealPhase ?? .opening,
                    accent: model.dailyReward.reward?.rarity.color ?? .gray,
                    box: Image("ChestCommon"),
                    openBox: Image("ChestCommonOpen"),
                    onDone: model.dailyReward.dismissReward,
                    card: {
                        if let reward = model.dailyReward.reward {
                            ManeuverRewardList(
                                rewards: [reward],
                                accent: reward.rarity.color,
                                headline: "Daily reward unlocked!"
                            )
                        }
                    }
                )
                .transition(.opacity)
            }
        }
        .onAppear {
            isVisible = true
            model.setVisible(scenePhase == .active)
        }
        .onDisappear {
            isVisible = false
            model.setVisible(false)
        }
        .onChange(of: scenePhase) { _, phase in model.setVisible(isVisible && phase == .active) }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await model.load()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                await model.tick()
            }
        }
        .onChange(of: model.isSyncing) { _, syncing in
            if !syncing && scenePhase == .active {
                Task { await model.load(synchronize: false) }
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { model.revealPhase != nil && model.isCurrentAccount },
            set: { if !$0 { model.dismissReward() } }
        )) {
            RewardRevealView(
                phase: model.revealPhase ?? .opening,
                accent: model.rewardRarity.color,
                box: Image(systemName: "dollarsign.circle.fill"),
                onDone: model.dismissReward
            ) {
                VStack(spacing: 14) {
                    Image("Coin")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text("+\(model.rewardCoins.formatted()) coins")
                        .font(.title.bold())
                    Text("Daily quest complete!")
                        .font(.headline)
                }
            }
        }
    }
}

#Preview {
    let assembler = RuleTheWorldAssembly.testing()
    DailyQuestsView(model: assembler.resolver.dailyQuestsViewModel())
}
