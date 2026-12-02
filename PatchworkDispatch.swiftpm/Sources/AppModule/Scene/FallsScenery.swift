import Rules
import SceneKit

extension BoardScene {
    /// Millrace Falls: the 10×10 island with a waterfall in its front edge, three terraces joined by
    /// stairs, and a river that rises by the windmill on the top terrace, falls over each terrace's
    /// edge, and pours out through the notch in the front of the island. Its drawbridges come in pairs.
    func buildFalls() {
        // Sunk below the lowest river's water, which its flat top would otherwise cover.
        addModel("meadow-cliff-falls-10", at: SIMD3(0, -0.2, 0))

        let rise = Float(Level.terraceRise)
        let river = riverCourse()
        for z in 0..<level.depth {
            for x in 0..<level.width {
                let point = Point(x, z)
                switch level.tile(at: point) {
                case "~", "b": continue
                case "m":
                    addTerrace(at: point)
                    addWindmill(at: position(of: point))
                default:
                    addTerrace(at: point)
                }
            }
        }

        let stone = material(0x8C8474, roughness: 0.9)
        for (index, point) in river.enumerated() {
            let top = Float(level.terrace(at: point)) * rise
            let (px, pz) = (worldX(point.x), worldZ(point.z))
            let surface = top - 0.22
            // The way the water runs from this tile: on to the next, or off the island at the end.
            let next = index + 1 < river.count ? river[index + 1] : nil
            let ahead = next.map { Direction(from: point, to: $0) } ?? .south
            let flow = SIMD2(Float(ahead.dx), Float(ahead.dz)) * BoardScene.canalFlow.y
            addWallBlock(at: point, top: top - 0.30)
            addBox(materials: [waterMaterial(BoardScene.water, flow: flow)], size: SIMD3(0.985, 0.08, 0.985),
                   at: SIMD3(px, top - 0.26, pz))
            addSparkles(over: SIMD2(0.985, 0.985), at: SIMD3(px, surface, pz))

            if level.tile(at: point) == "b" {
                addDrawbridge(at: point, across: .north, top: top) { !$0.raised.contains(point) }
            }
            if index == 0 {
                // A stone headwall where the river rises at the back of the top terrace.
                addBox(materials: [stone], size: SIMD3(0.985, 0.2, 0.08), at: SIMD3(px, top - 0.2, pz - 0.46))
            }

            // Where the river leaves a terrace, it tips over the edge to the one below; at the end
            // it falls out through the cliff's notch, into the cliff's own waterfall.
            let drop = next.map { top - Float(level.terrace(at: $0)) * rise } ?? 1.2
            guard drop > 0.01 else { continue }
            let outward = SIMD3(Float(ahead.dx), 0, Float(ahead.dz))
            let across = SIMD3(outward.z, 0, -outward.x) * 0.47
            let edge = SIMD3(px, 0, pz) + outward * 0.5
            let rows: [(Float, Float, Float)] = next == nil
                ? [(0.005, -0.03, 1), (-0.01, 0.004, 1), (-0.08, 0.025, 1), (-0.5, 0.05, 1), (-1.1, 0.06, 0)]
                : [(0.005, -0.03, 1), (-0.01, 0.004, 1), (-0.06, 0.018, 1),
                   (-drop * 0.5, 0.022, 1), (-drop + 0.02, 0.024, 0.7)]
            addFall(rows.map { row in
                let centre = edge + outward * row.1 + SIMD3(0, surface + row.0, 0)
                return FallRow(left: centre - across, right: centre + across, opacity: row.2)
            }, outward: outward)
        }
    }

    /// The river's tiles in the order the water runs: from its source at the back edge, each tile
    /// to its one watery neighbour not yet visited.
    private func riverCourse() -> [Point] {
        let water = { (point: Point) in self.level.tile(at: point) == "~" || self.level.tile(at: point) == "b" }
        guard let source = (0..<level.width).map({ Point($0, 0) }).first(where: water) else { return [] }
        var course = [source]
        var seen: Set<Point> = [source]
        while let last = course.last,
              let next = Direction.allCases.map({ last + $0 }).first(where: { water($0) && !seen.contains($0) }) {
            course.append(next)
            seen.insert(next)
        }
        return course
    }
}

private extension Direction {
    /// The direction from a tile to its neighbour.
    init(from: Point, to: Point) {
        self = Direction.allCases.first { from + $0 == to } ?? .south
    }
}
