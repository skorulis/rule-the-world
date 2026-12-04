import ASKCoordinator
import Knit
import SwiftUI

struct MainPathRenderer: CoordinatorPathRenderer {
    typealias PathType = MainPath

    let resolver: Resolver

    @MainActor @ViewBuilder
    func render(path: MainPath, in coordinator: Coordinator) -> some View {
        Group {
            switch path {
            case .signedOut, .hexMap, .visitLog, .profile, .stats, .eventLog, .deleteAccount, .bannerEditor, .settings:
                renderMain(path: path)
            default:
                renderSecondary(path: path, in: coordinator)
            }
        }
        .analyticsScreen(screen(for: path), analytics: resolver.analyticsService())
    }

    private func screen(for path: MainPath) -> AnalyticsScreen? {
        switch path {
        case .hexMap: .map
        case .visitLog: .visitLog
        case .profile: .profile
        case .stats: .stats
        case .leaderboards: .leaderboards
        case .eventLog: .eventLog
        case .deleteAccount: .deleteAccount
        case .bannerEditor: .bannerEditor
        case .maneuverInventory: .inventory
        case .territories: .territories
        case .territoryRanks: .territoryRanks
        case .dailyQuests: .dailyQuests
        case .shop: .shop
        case .notificationSettings: .notificationSettings
        case .privacyPolicy: .privacyPolicy
        case .settings: .settings
        default: nil
        }
    }

    @MainActor @ViewBuilder
    private func renderMain(path: MainPath) -> some View {
        switch path {
        case .signedOut:
            SignedOutView(loginModel: LoginViewModel.make(resolver: resolver), analytics: resolver.analyticsService())
        case .hexMap:
            HexMapView(
                model: HexMapViewModel.make(resolver: resolver),
                maneuverInventory: ManeuverInventoryViewModel.make(resolver: resolver)
            )
        case .visitLog:
            HexVisitLogListView(model: HexVisitLogListViewModel.make(resolver: resolver))
        case .profile:
            ProfileView(model: ProfileViewModel.make(resolver: resolver))
        case .stats:
            StatsView(model: StatsViewModel.make(resolver: resolver))
        case .eventLog:
            EventLogView(model: EventLogViewModel.make(resolver: resolver))
        case .deleteAccount:
            DeleteAccountView(model: DeleteAccountViewModel.make(resolver: resolver))
        case let .bannerEditor(userID):
            BannerEditorView(model: BannerEditorViewModel.make(resolver: resolver, userID: userID))
        case .settings:
            SettingsView()
        default:
            EmptyView()
        }
    }

    @MainActor @ViewBuilder
    private var dailyRewards: some View {
        if resolver.tutorialQuestService().dailyRewardsUnlocked {
            DailyQuestsView(model: DailyQuestsViewModel.make(resolver: resolver))
        } else {
            ContentUnavailableView {
                Label("Daily Rewards Locked", systemImage: "lock.fill")
            } description: {
                Text("Complete the five-tile tutorial quest to unlock Daily Rewards.")
            }
        }
    }

    @MainActor @ViewBuilder
    private func renderSecondary(path: MainPath, in coordinator: Coordinator) -> some View {
        switch path {
        case let .maneuverInventory(model):
            ManeuverInventoryView(model: model)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { coordinator.dismiss() }
                    }
                }
        case .leaderboards:
            LeaderboardsView(model: LeaderboardsViewModel.make(resolver: resolver))
        case .territories:
            TerritoriesView(model: TerritoriesViewModel.make(resolver: resolver))
        case let .territoryRanks(item):
            TerritoryRanksView(item: item)
        case .dailyQuests:
            dailyRewards
        case .shop:
            ShopView(model: ShopViewModel.make(resolver: resolver))
        case .notificationSettings:
            NotificationSettingsView(pushService: resolver.pushNotificationService())
        case .privacyPolicy:
            if let url = URL(string: "\(resolver.endpointService().endpoint.baseURL)/privacy") {
                WebPageView(title: "Privacy Policy", url: url)
            }
        case let .notification(notification, _):
            NotificationBanner(
                title: notification.title,
                message: notification.message,
                icon: notification.icon,
                rarity: notification.rarity
            )
        default:
            EmptyView()
        }
    }
}
