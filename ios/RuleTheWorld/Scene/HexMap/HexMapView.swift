import ASKCoordinator
import MapKit
import SwiftUI

struct HexMapView: View {
    @State var model: HexMapViewModel
    @State var maneuverInventory: ManeuverInventoryViewModel
    @State private var isManeuverDockExpanded = false
    @State private var isLegendPresented = false
    @State private var topControlsHeight: CGFloat = 0
    @State private var regionControlsHeight: CGFloat = 0
    @State private var bottomControlsHeight: CGFloat = 0
    @State private var tutorialHeight: CGFloat = 0
    @State private var tutorialContentHeight: CGFloat = 230
    @Environment(\.coordinator) private var coordinator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HexMapViewRepresentable(
            initialRegion: model.initialRegion,
            snapshot: model.snapshot,
            mode: model.mapMode,
            grid: model.grid,
            userStatus: model.userStatus,
            selectedRegion: model.selectedRegion,
            maneuverEffect: maneuverInventory.mapEffect,
            reduceMotion: reduceMotion,
            animationsEnabled: scenePhase == .active,
            maneuverTopInset: max(topControlsHeight, regionControlsHeight),
            maneuverBottomInset: bottomControlsHeight + tutorialHeight,
            onManeuverWindowProvider: { model.unobscuredManeuverWindow = $0 },
            onManeuverCenterProvider: { model.unobscuredManeuverCenter = $0 },
            onCameraChange: { zoomScale, region, visibleWidthMeters in
                model.cameraChanged(zoomScale: zoomScale, region: region, visibleWidthMeters: visibleWidthMeters)
                maneuverInventory.cameraMoved()
            },
            onTap: { coordinate in
                model.tapped(coordinate: coordinate)
            }
        )
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) {
            if let region = model.selectedRegion {
                Button {
                    model.regionDetail = region.boundary
                } label: {
                    Text(region.boundary.name)
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(.ultraThinMaterial, in: .capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Region details")
                .accessibilityValue(region.boundary.name)
                .padding()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { regionControlsHeight = $0 }
                .onDisappear { regionControlsHeight = 0 }
            }
        }
        .overlay(alignment: .topTrailing) {
            VStack(spacing: -8) {
                HStack(spacing: 8) {
                    if model.tutorialQuests.dailyRewardsUnlocked {
                        Button {
                            coordinator?.push(MainPath.dailyQuests)
                        } label: {
                            HexSymbol("checklist", color: BannerColor.gold.color, size: .small)
                                .countBadge(model.questBadgeCount)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Daily Rewards")
                        .accessibilityValue(model.questBadgeAccessibilityValue)
                    }
                    Button {
                        coordinator?.push(MainPath.profile)
                    } label: {
                        HexSymbol("person.crop.circle", color: .gray, size: .small)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Profile")
                }
                if model.tutorialQuests.isUnlocked(.maneuvers) {
                    Button {
                        maneuverInventory.selectedItemID = nil
                        isManeuverDockExpanded.toggle()
                    } label: {
                        HexSymbol("arrow.triangle.swap", color: BannerColor.gold.color, size: .small)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Maneuvers")
                    .accessibilityValue(maneuverInventory.totalCount.formatted())
                }
            }
            .padding()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topControlsHeight = $0 }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Spacer(minLength: 0)
                    Group {
                        if isManeuverDockExpanded, model.tutorialQuests.isUnlocked(.maneuvers) {
                            ManeuverDockView(model: maneuverInventory) {
                                maneuverInventory.selectedItemID = nil
                                isManeuverDockExpanded = false
                            }
                            .padding()
                        } else {
                            mapModeControls
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomControlsHeight = $0 }
                tutorialCard
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await model.tutorialQuests.runForeground()
        }
        .animation(.default, value: model.selectedRegion)
        .onAppear {
            maneuverInventory.setMapEffectsVisible(scenePhase == .active)
            maneuverInventory.mapWindowProvider = { model.maneuverWindow }
            maneuverInventory.mapCenterProvider = { model.maneuverCenter }
            maneuverInventory.mapIsAtHexResolution = model.displayedResolution == HexGridService.baseResolution
        }
        .onChange(of: maneuverInventory.battleMapInfos) {
            maneuverInventory.mapDataChanged()
        }
        .onChange(of: model.displayedResolution) {
            maneuverInventory.mapIsAtHexResolution = model.displayedResolution == HexGridService.baseResolution
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await maneuverInventory.load()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await model.refreshGameDay()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await model.runQuestUpdates()
        }
        .onChange(of: model.isSyncingVisits) { _, syncing in
            if !syncing && scenePhase == .active {
                Task { await model.refreshQuests() }
            }
        }
        .onChange(of: maneuverInventory.activationID) {
            guard scenePhase == .active else { return }
            Task { await model.refreshQuests() }
        }
        .onChange(of: scenePhase) {
            maneuverInventory.setMapEffectsVisible(scenePhase == .active)
        }
        .onDisappear {
            maneuverInventory.setMapEffectsVisible(false)
            model.cancelRegionSelection()
        }
        .sheet(item: $model.selectedCell) { cell in
            HexCellDetailView(model: model.makeCellDetailViewModel(for: cell))
        }
        .sheet(isPresented: $isLegendPresented) {
            NavigationStack {
                HexMapInfoView(initialMode: model.mapMode)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isLegendPresented = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $model.regionDetail) { region in
            NavigationStack {
                RegionDetailView(model: model.makeRegionDetailViewModel(for: region))
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { model.regionDetail = nil }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var tutorialCard: some View {
        if model.tutorialQuests.activeQuest != nil || !model.tutorialQuests.hasLoaded {
            ScrollView {
                TutorialQuestCard(
                    quest: model.tutorialQuests.activeQuest,
                    isLoading: model.tutorialQuests.isLoading,
                    isClaiming: model.tutorialQuests.isClaiming,
                    errorMessage: model.tutorialQuests.errorMessage,
                    onClaim: { Task { await model.tutorialQuests.claim() } },
                    onRetry: { Task { await model.retryTutorial() } },
                    onOpenDailyRewards: {
                        if model.tutorialQuests.dailyRewardsUnlocked { coordinator?.push(MainPath.dailyQuests) }
                    }
                )
                .padding(.horizontal)
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tutorialContentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(tutorialContentHeight, 230))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tutorialHeight = $0 }
            .onDisappear { tutorialHeight = 0 }
        }
    }

    private var mapModeControls: some View {
        VStack(spacing: -8) {
            Button {
                isLegendPresented = true
            } label: {
                HexSymbol("questionmark", color: BannerColor.gold.color, size: .small)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Map legend")
            HStack(spacing: 8) {
                ForEach(HexMapMode.allCases) { mode in
                    Button {
                        model.mapMode = mode
                    } label: {
                        HexSymbol(
                            mode.systemImage,
                            color: model.mapMode == mode ? mode.badgeColor : .gray,
                            size: .small
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mode.title)
                    .accessibilityAddTraits(model.mapMode == mode ? .isSelected : [])
                }
            }
        }
        .padding()
        .animation(.default, value: model.mapMode)
    }
}
