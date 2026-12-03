import ASKCoordinator
import MapKit
import SwiftUI

struct HexMapView: View {
    @State var model: HexMapViewModel
    @State var powerUpInventory: PowerUpInventoryViewModel
    @State private var isPowerUpDockExpanded = false
    @State private var isLegendPresented = false
    @State private var topControlsHeight: CGFloat = 0
    @State private var regionControlsHeight: CGFloat = 0
    @State private var bottomControlsHeight: CGFloat = 0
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
            powerUpEffect: powerUpInventory.mapEffect,
            reduceMotion: reduceMotion,
            animationsEnabled: scenePhase == .active,
            powerUpTopInset: max(topControlsHeight, regionControlsHeight),
            powerUpBottomInset: bottomControlsHeight,
            onPowerUpWindowProvider: { model.unobscuredPowerUpWindow = $0 },
            onPowerUpCenterProvider: { model.unobscuredPowerUpCenter = $0 },
            onCameraChange: { zoomScale, region, visibleWidthMeters in
                model.cameraChanged(zoomScale: zoomScale, region: region, visibleWidthMeters: visibleWidthMeters)
                powerUpInventory.cameraMoved()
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
                    Button {
                        coordinator?.push(MainPath.dailyQuests)
                    } label: {
                        HexSymbol("checklist", color: BannerColor.gold.color, size: .small)
                            .countBadge(model.questBadgeCount)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Daily Rewards")
                    .accessibilityValue(model.questBadgeAccessibilityValue)
                    Button {
                        coordinator?.push(MainPath.profile)
                    } label: {
                        HexSymbol("person.crop.circle", color: .gray, size: .small)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Profile")
                }
                Button {
                    powerUpInventory.selectedItemID = nil
                    isPowerUpDockExpanded.toggle()
                } label: {
                    HexSymbol("sparkles", color: BannerColor.gold.color, size: .small)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Power-ups")
                .accessibilityValue(powerUpInventory.totalCount.formatted())
            }
            .padding()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topControlsHeight = $0 }
        }
        .overlay(alignment: .bottomTrailing) {
            Group {
                if isPowerUpDockExpanded {
                    PowerUpDockView(model: powerUpInventory) {
                        powerUpInventory.selectedItemID = nil
                        isPowerUpDockExpanded = false
                    }
                    .padding()
                } else {
                    mapModeControls
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomControlsHeight = $0 }
        }
        .animation(.default, value: model.selectedRegion)
        .onAppear {
            powerUpInventory.setMapEffectsVisible(scenePhase == .active)
            powerUpInventory.mapWindowProvider = { model.powerUpWindow }
            powerUpInventory.mapCenterProvider = { model.powerUpCenter }
            powerUpInventory.mapIsAtHexResolution = model.displayedResolution == HexGridService.baseResolution
        }
        .onChange(of: powerUpInventory.battleMapInfos) {
            powerUpInventory.mapDataChanged()
        }
        .onChange(of: model.displayedResolution) {
            powerUpInventory.mapIsAtHexResolution = model.displayedResolution == HexGridService.baseResolution
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await powerUpInventory.load()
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
        .onChange(of: powerUpInventory.activationID) {
            guard scenePhase == .active else { return }
            Task { await model.refreshQuests() }
        }
        .onChange(of: scenePhase) {
            powerUpInventory.setMapEffectsVisible(scenePhase == .active)
        }
        .onDisappear {
            powerUpInventory.setMapEffectsVisible(false)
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
