import MapKit

extension HexGridOverlayRenderer {
    /// Pieces of a lifted boundary edge not hidden behind the lifted top faces
    /// of cells in front of it (south on screen). Strokes are drawn last, so
    /// without this the border of a taller cell behind would paint over the
    /// translucent face of a nearer tile.
    func visibleEdgeSegments(
        edge: HexCellEdge,
        lift edgeLift: CGFloat,
        geometry: CollectedGeometry,
        hexEdge: CGFloat
    ) -> [(start: CGPoint, end: CGPoint)] {
        let start = CGPoint(x: edge.start.x, y: edge.start.y - edgeLift)
        let end = CGPoint(x: edge.end.x, y: edge.end.y - edgeLift)
        let midY = (edge.start.y + edge.end.y) / 2
        var intervals: [(lower: CGFloat, upper: CGFloat)] = [(0, 1)]
        for cell in geometry.cells where cell.sortY > midY {
            // The edge sits on the perimeter of its own adjacent cells' faces;
            // they would report the segment as covered and erase the border.
            guard !cell.edges.contains(where: { $0.key == edge.key }) else { continue }
            let cellLift = lift(cell.key.level, hexEdge: hexEdge)
            let face = cell.boundary.map {
                let point = point(for: MKMapPoint($0))
                return CGPoint(x: point.x, y: point.y - cellLift)
            }
            guard let covered = coveredInterval(from: start, to: end, inside: face) else { continue }
            intervals = intervals.flatMap { subtractInterval(covered, from: $0) }
            if intervals.isEmpty { break }
        }
        return intervals.map {
            (
                start: CGPoint(
                    x: start.x + (end.x - start.x) * $0.lower,
                    y: start.y + (end.y - start.y) * $0.lower
                ),
                end: CGPoint(
                    x: start.x + (end.x - start.x) * $0.upper,
                    y: start.y + (end.y - start.y) * $0.upper
                )
            )
        }
    }

    /// Interval along segment start→end lying inside a convex polygon, as
    /// parameters t in [0, 1]. Solved per polygon edge with a linear
    /// half-plane test; polygon orientation doesn't matter because the
    /// inside is defined by which side holds the centroid.
    func coveredInterval(
        from start: CGPoint, to end: CGPoint, inside polygon: [CGPoint]
    ) -> (lower: CGFloat, upper: CGFloat)? {
        guard polygon.count > 2 else { return nil }
        var centroid = CGPoint.zero
        for vertex in polygon {
            centroid.x += vertex.x
            centroid.y += vertex.y
        }
        centroid.x /= CGFloat(polygon.count)
        centroid.y /= CGFloat(polygon.count)
        var lower: CGFloat = 0, upper: CGFloat = 1
        for index in polygon.indices {
            let vertex = polygon[index]
            let next = polygon[index + 1 == polygon.count ? 0 : index + 1]
            let dx = next.x - vertex.x, dy = next.y - vertex.y
            func side(_ point: CGPoint) -> CGFloat {
                dx * (point.y - vertex.y) - dy * (point.x - vertex.x)
            }
            let inside = side(centroid)
            guard inside != 0 else { continue }
            let f0 = side(start), f1 = side(end)
            let slope = f1 - f0
            if slope == 0 {
                if f0 * inside < 0 { return nil }
            } else {
                let crossing = -f0 / slope
                if slope * inside > 0 {
                    lower = max(lower, crossing)
                } else {
                    upper = min(upper, crossing)
                }
                if lower > upper { return nil }
            }
        }
        return (lower, upper)
    }

    /// `interval` minus `covered`, yielding zero to two remaining pieces.
    func subtractInterval(
        _ covered: (lower: CGFloat, upper: CGFloat),
        from interval: (lower: CGFloat, upper: CGFloat)
    ) -> [(lower: CGFloat, upper: CGFloat)] {
        var pieces: [(lower: CGFloat, upper: CGFloat)] = []
        if covered.lower > interval.lower {
            pieces.append((interval.lower, min(covered.lower, interval.upper)))
        }
        if covered.upper < interval.upper {
            pieces.append((max(covered.upper, interval.lower), interval.upper))
        }
        return pieces
    }
}
