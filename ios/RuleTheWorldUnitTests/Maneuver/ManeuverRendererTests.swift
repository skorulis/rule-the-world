import Foundation
import MapKit
import Testing
import os
@testable import RuleTheWorld

@MainActor
struct ManeuverRendererTests {
    private func effect() -> ManeuverEffect {
        ManeuverEffect(
            id: UUID(), type: .defend, rarity: .rare, bonus: 2,
            cells: [HexCell(rawValue: 0x8a2830828767fff)], startedAt: .now
        )
    }

    @Test func unchangedPresentationDoesNotRequestRedraw() {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        #expect(!renderer.updatePresentation(effect: nil, reduceMotion: false, animationsEnabled: true))
        let effect = effect().confirmed()
        #expect(renderer.updatePresentation(effect: effect, reduceMotion: false, animationsEnabled: true))
        #expect(!renderer.updatePresentation(effect: effect, reduceMotion: false, animationsEnabled: true))
        #expect(renderer.updatePresentation(effect: nil, reduceMotion: false, animationsEnabled: false))
        #expect(!renderer.updatePresentation(effect: nil, reduceMotion: false, animationsEnabled: false))
        renderer.stopAnimations()
    }

    @Test func pendingEffectRemovalRequestsRedraw() {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        let effect = effect()
        #expect(renderer.updatePresentation(effect: effect, reduceMotion: false, animationsEnabled: true))
        #expect(!renderer.updatePresentation(effect: effect, reduceMotion: false, animationsEnabled: true))
        #expect(renderer.updatePresentation(effect: nil, reduceMotion: false, animationsEnabled: true))
        #expect(renderer.state.withLock { $0.maneuvers.effects.isEmpty })
    }

    @Test func previewEffectRequestsRedrawWithoutAnimation() {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        var preview = effect()
        preview.phase = .preview
        #expect(renderer.updatePresentation(effect: preview, reduceMotion: false, animationsEnabled: true))
        #expect(renderer.state.withLock { $0.maneuvers.effects == [preview] && !$0.maneuvers.needsAnimation })
        #expect(renderer.updatePresentation(effect: nil, reduceMotion: false, animationsEnabled: true))
        #expect(renderer.state.withLock { $0.maneuvers.effects.isEmpty })
        renderer.stopAnimations()
    }

    @Test func geometryReusesPathsAndInvalidatesForSnapshotAndMode() throws {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        let cell = HexCell(rawValue: 0x8a2830828767fff)
        let center = try #require(renderer.boundary(of: cell).first)
        let region = MKCoordinateRegion(
            center: center, span: MKCoordinateSpan(latitudeDelta: 0.002, longitudeDelta: 0.002)
        )
        renderer.update(snapshot: HexOwnershipSnapshot(states: [cell: .owned]), mode: .territory)
        let first = renderer.collectedGeometry(in: region, resolution: 10, hexEdge: 100, flipping: false)
        let reused = renderer.collectedGeometry(in: region, resolution: 10, hexEdge: 100, flipping: false)
        let originalPath = try #require(first.topPaths[.normal(.owned)])
        #expect(originalPath === reused.topPaths[.normal(.owned)])
        #expect(renderer.geometryCache.withLock { $0.geometries.count == 1 })
        renderer.update(
            snapshot: HexOwnershipSnapshot(states: [cell: .owned], visitedToday: [cell]), mode: .territory
        )
        let visited = renderer.collectedGeometry(in: region, resolution: 10, hexEdge: 100, flipping: false)
        #expect(visited.topPaths[.visitedToday] != nil)
        #expect(visited.topPaths[.normal(.owned)] == nil)
        renderer.update(snapshot: HexOwnershipSnapshot(states: [cell: .rivalOwned]), mode: .exploration)
        let exploration = renderer.collectedGeometry(in: region, resolution: 10, hexEdge: 100, flipping: false)
        #expect(exploration.cells.isEmpty)
        renderer.stopAnimations()
    }

    @Test func geometrySeparatesFlipAndSettledPhases() throws {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        let cell = HexCell(rawValue: 0x8a2830828767fff)
        let center = try #require(renderer.boundary(of: cell).first)
        let region = MKCoordinateRegion(
            center: center, span: MKCoordinateSpan(latitudeDelta: 0.002, longitudeDelta: 0.002)
        )
        renderer.update(snapshot: HexOwnershipSnapshot(states: [cell: .rivalOwned]), mode: .territory)
        renderer.update(snapshot: HexOwnershipSnapshot(states: [cell: .owned]), mode: .territory)
        let flipping = renderer.collectedGeometry(in: region, resolution: 10, hexEdge: 100, flipping: true)
        let settled = renderer.collectedGeometry(in: region, resolution: 10, hexEdge: 100, flipping: false)
        #expect(flipping.flipping.count == 1)
        #expect(settled.flipping.isEmpty)
        #expect(settled.cells.count == 1)
        #expect(settled.topPaths[.normal(.owned)] != nil)
        renderer.stopAnimations()
    }

    @Test func animationDamageCoversEffectWithoutInvalidatingWholeMap() throws {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        renderer.state.withLock { $0.drawingScales = [9: 1, 10: 1] }
        let effect = effect()
        renderer.updatePresentation(effect: effect, reduceMotion: false, animationsEnabled: true)
        let damage = try #require(renderer.state.withLock { $0.animationRects[10] })
        #expect(!damage.isNull)
        #expect(damage.size.width < MKMapRect.world.size.width / 100)
        for coordinate in renderer.boundary(of: effect.cells[0]) {
            #expect(damage.contains(MKMapPoint(coordinate)))
        }
        #expect(renderer.state.withLock { $0.animationRects[9]?.isNull == true })
        renderer.updatePresentation(effect: nil, reduceMotion: false, animationsEnabled: true)
        #expect(renderer.state.withLock { $0.animationRects[10]?.isNull == true })
    }

    @Test func teardownClearsEffectsAndFlipState() {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        renderer.updatePresentation(effect: effect().confirmed(), reduceMotion: false, animationsEnabled: true)
        #expect(renderer.state.withLock { $0.maneuvers.needsAnimation })
        renderer.stopAnimations()
        #expect(renderer.state.withLock { $0.maneuvers.effects.isEmpty })
        #expect(renderer.state.withLock { !$0.animationsEnabled && $0.animationStart == 0 })
    }

    @Test func displayLinkDoesNotRetainRenderer() {
        var renderer: HexGridOverlayRenderer? = HexGridOverlayRenderer(
            overlay: HexGridOverlay(), grid: HexGridService()
        )
        weak var released = renderer
        renderer?.updatePresentation(effect: effect().confirmed(), reduceMotion: false, animationsEnabled: true)
        renderer = nil
        #expect(released == nil)
    }

    @Test func reducedMotionSkipsOwnershipFlipButKeepsEffect() {
        let renderer = HexGridOverlayRenderer(overlay: HexGridOverlay(), grid: HexGridService())
        let cell = HexCell(rawValue: 0x8a2830828767fff)
        renderer.update(snapshot: HexOwnershipSnapshot(states: [:]), mode: .territory)
        renderer.updatePresentation(effect: effect().confirmed(), reduceMotion: true, animationsEnabled: true)
        renderer.update(snapshot: HexOwnershipSnapshot(states: [cell: .owned]), mode: .territory)
        #expect(renderer.state.withLock { $0.animationStart == 0 })
        #expect(renderer.state.withLock { $0.reduceMotion && $0.maneuvers.needsAnimation })
        renderer.stopAnimations()
    }
}
