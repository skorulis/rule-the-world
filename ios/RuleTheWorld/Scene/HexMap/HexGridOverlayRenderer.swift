import MapKit
import SwiftUI
import os

final class HexGridOverlayRenderer: MKOverlayRenderer {
    nonisolated private static let flipDuration: CFTimeInterval = 0.5

    let grid: HexGridService
    private var displayLink: CADisplayLink?
    let geometryCache = OSAllocatedUnfairLock(initialState: GeometryCache())

    struct GeometryKey: Hashable {
        let x: Double
        let y: Double
        let width: Double
        let height: Double
        let resolution: Int
        let hexEdge: CGFloat
        let revision: Int
        let flipping: Bool
    }

    struct GeometryCache {
        var boundaries: [HexCell: [CLLocationCoordinate2D]] = [:]
        var geometries: [GeometryKey: CollectedGeometry] = [:]
    }

    struct State {
        var snapshot = HexOwnershipSnapshot(states: [:])
        var mode: HexMapMode = .territory
        var previousSnapshot = HexOwnershipSnapshot(states: [:])
        var hasReceivedSnapshot = false
        var animationStart: CFTimeInterval = 0
        var maneuvers = ManeuverEffectPlayback()
        var reduceMotion = false
        var animationsEnabled = true
        var geometryRevision = 0
        var drawingScales: [Int: MKZoomScale] = [:]
        var animationRects: [Int: MKMapRect] = [:]
        var aggregateCache: [Int: (states: [HexCell: HexState], levels: [HexCell: Int])] = [:]
        var visitCache: [Int: Set<HexCell>] = [:]
        var changedCellsCache: [Int: [HexCell: (from: HexState, to: HexState)]] = [:]
    }

    let state = OSAllocatedUnfairLock<State>(initialState: State())

    init(overlay: MKOverlay, grid: HexGridService) {
        self.grid = grid
        super.init(overlay: overlay)
    }

    deinit {
        displayLink?.invalidate()
    }

    func update(snapshot: HexOwnershipSnapshot, mode: HexMapMode) {
        let (changed, animate) = state.withLock { state -> (Bool, Bool) in
            let modeChanged = state.mode != mode
            state.mode = mode
            guard state.snapshot != snapshot || modeChanged else {
                return (false, false)
            }
            let animate = state.animationsEnabled && !state.reduceMotion && !modeChanged && mode == .territory
                && state.hasReceivedSnapshot && state.snapshot != snapshot
            if animate {
                state.previousSnapshot = state.snapshot
                state.animationStart = CACurrentMediaTime()
            } else {
                state.previousSnapshot = snapshot
                state.animationStart = 0
            }
            state.hasReceivedSnapshot = true
            state.snapshot = snapshot
            state.geometryRevision += 1
            state.animationRects = [:]
            state.aggregateCache = [:]
            state.visitCache = [:]
            state.changedCellsCache = [:]
            return (true, animate)
        }
        if animate {
            startDisplayLink()
        }
        if changed {
            setNeedsDisplay()
        }
    }

    @discardableResult
    func updatePresentation(effect: ManeuverEffect?, reduceMotion: Bool, animationsEnabled: Bool) -> Bool {
        let changed = state.withLock { state in
            let previousEffects = state.maneuvers.effects
            let settingsChanged = state.reduceMotion != reduceMotion || state.animationsEnabled != animationsEnabled
            state.reduceMotion = reduceMotion
            state.animationsEnabled = animationsEnabled
            state.maneuvers.update(effect, at: .now, reduceMotion: reduceMotion, enabled: animationsEnabled)
            guard settingsChanged || previousEffects != state.maneuvers.effects else { return false }
            state.animationRects = [:]
            if reduceMotion || !animationsEnabled {
                state.animationStart = 0
                state.previousSnapshot = state.snapshot
                state.changedCellsCache = [:]
                state.geometryRevision += 1
            }
            return true
        }
        guard changed else { return false }
        animationTick()
        setNeedsDisplay()
        return true
    }

    func stopAnimations() {
        displayLink?.invalidate()
        displayLink = nil
        state.withLock { state in
            state.maneuvers.stop()
            state.animationStart = 0
            state.previousSnapshot = state.snapshot
            state.changedCellsCache = [:]
            state.animationsEnabled = false
            state.geometryRevision += 1
            state.animationRects = [:]
        }
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(
            target: HexAnimationTarget(renderer: self), selector: #selector(HexAnimationTarget.tick)
        )
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    fileprivate func animationTick() {
        let animate = state.withLock { state in
            state.maneuvers.prune(at: .now, reduceMotion: state.reduceMotion)
            return state.animationsEnabled && (
                state.maneuvers.needsAnimation || CACurrentMediaTime() - state.animationStart < Self.flipDuration
            )
        }
        if animate {
            startDisplayLink()
        } else {
            displayLink?.invalidate()
            displayLink = nil
        }
        invalidateAnimationRegions()
    }

    private func invalidateAnimationRegions() {
        let presentation = state.withLock { ($0.drawingScales, $0.maneuvers.effects, $0.mode) }
        for (resolution, zoomScale) in presentation.0 {
            let cached = state.withLock { $0.animationRects[resolution] }
            let damage: MKMapRect
            if let cached {
                damage = cached
            } else {
                var cells = presentation.2 == .territory ? Set(changedCells(at: resolution).keys) : []
                if resolution == HexGridService.baseResolution {
                    cells.formUnion(presentation.1.flatMap(\.cells))
                }
                let bounds = cells.reduce(MKMapRect.null) { result, cell in
                    boundary(of: cell).reduce(result) { bounds, coordinate in
                        let point = MKMapPoint(coordinate)
                        return bounds.union(MKMapRect(x: point.x, y: point.y, width: 0, height: 0))
                    }
                }
                if bounds.isNull {
                    damage = bounds
                } else {
                    let latitude = MKMapPoint(x: bounds.midX, y: bounds.midY).coordinate.latitude
                    let edge = sqrt(HexZoomPolicy.averageHexagonAreaM2[resolution] / 2.598)
                        * MKMapPointsPerMeterAtLatitude(latitude)
                    let padding = edge * (2 + Double(HexElevationPolicy.maxLiftLevel)
                        * Double(HexElevationPolicy.stepFraction)) + 180 / Double(zoomScale)
                    damage = bounds.insetBy(dx: -padding, dy: -padding)
                }
                state.withLock { state in
                    if state.drawingScales[resolution] == zoomScale {
                        state.animationRects[resolution] = damage
                    }
                }
            }
            if !damage.isNull {
                setNeedsDisplay(damage, zoomScale: zoomScale)
            }
        }
    }

    override func canDraw(_ mapRect: MKMapRect, zoomScale: MKZoomScale) -> Bool {
        true
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let center = MKMapPoint(x: mapRect.midX, y: mapRect.midY)
        let latitude = center.coordinate.latitude
        guard let resolution = HexZoomPolicy.resolution(forZoomScale: zoomScale, latitude: latitude) else {
            return
        }

        let hexEdgeMeters = sqrt(HexZoomPolicy.averageHexagonAreaM2[resolution] / 2.598)
        let hexEdge = hexEdgeMeters * MKMapPointsPerMeterAtLatitude(latitude)
        var paddingPoints = hexEdge * 1.5
        // Lifted tops extend beyond the cell footprint; pull in cells just offscreen.
        paddingPoints += Double(lift(HexElevationPolicy.maxLiftLevel, hexEdge: hexEdge))
        let paddedRect = mapRect.insetBy(dx: -paddingPoints, dy: -paddingPoints)
        let region = MKCoordinateRegion(paddedRect)

        state.withLock { state in
            if state.drawingScales[resolution] != zoomScale {
                state.drawingScales[resolution] = zoomScale
                state.animationRects[resolution] = nil
            }
        }
        let elapsed = state.withLock { CACurrentMediaTime() - $0.animationStart }
        let geometry = collectedGeometry(
            in: region, resolution: resolution, hexEdge: hexEdge,
            flipping: elapsed < Self.flipDuration
        )

        for cell in geometry.cells {
            drawPlateau(
                cell: cell, geometry: geometry,
                hexEdge: hexEdge, zoomScale: zoomScale, in: context
            )
        }
        strokeOverlays(geometry: geometry, hexEdge: hexEdge, zoomScale: zoomScale, in: context)
        let progress = min(max(elapsed / Self.flipDuration, 0), 1)
        for item in geometry.flipping {
            drawCrossfade(cell: item, progress: progress, zoomScale: zoomScale, in: context)
        }
        if resolution == HexGridService.baseResolution {
            drawManeuvers(in: mapRect, hexEdge: hexEdge, zoomScale: zoomScale, context: context)
        }
    }
}

@MainActor
private final class HexAnimationTarget: NSObject {
    weak var renderer: HexGridOverlayRenderer?

    init(renderer: HexGridOverlayRenderer) {
        self.renderer = renderer
    }

    @objc func tick() {
        renderer?.animationTick()
    }
}
