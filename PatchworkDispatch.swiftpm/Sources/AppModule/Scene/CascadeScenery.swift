import Rules
import SceneKit

extension BoardScene {
    /// Cascade Falls: the canal's cliff grown to a 7×7 island, three terraces joined by stairs, and a
    /// stream down the middle that drops over each terrace's edge, runs under a footbridge, and leaves
    /// through the cliff's sluice in a long fall.
    func buildCascade() {
        // At 1.4 times its size the 5×5 cliff's edges meet the 7×7 board's.
        let scale: Float = 1.4
        let cliff = addModel("canal-cliff-flush-fit-v2", at: .zero)
        cliff.simdScale = SIMD3(repeating: scale)

        let rise = Float(Level.terraceRise)
        let water = waterMaterial(BoardScene.water, flow: BoardScene.canalFlow)
        for z in 0..<level.depth {
            for x in 0..<level.width {
                let point = Point(x, z)
                let tile = level.tile(at: point)
                guard tile == "~" || tile == "b" else {
                    addTerrace(at: point)
                    continue
                }
                let top = Float(level.terrace(at: point)) * rise
                let (px, pz) = (worldX(x), worldZ(z))
                // The front tile narrows into the sluice instead.
                if z == level.depth - 1 { continue }
                addWallBlock(at: point, top: top - 0.30)
                addBox(materials: [water], size: SIMD3(0.985, 0.08, 1.0), at: SIMD3(px, top - 0.26, pz))
                addSparkles(over: SIMD2(0.985, 1.0), at: SIMD3(px, top - 0.22, pz))
                if tile == "b" { addFootbridge(at: point, top: top) }

                // Where the next row down the stream sits a terrace lower, the water tips over the edge.
                let below = Point(x, z + 1)
                let drop = top - Float(level.terrace(at: below)) * rise
                if drop > 0.01 {
                    let edge = pz + 0.5, surface = top - 0.22
                    let rows: [(Float, Float)] = [
                        (surface + 0.005, edge - 0.03), (surface - 0.01, edge + 0.004), (surface - 0.06, edge + 0.018),
                        (surface - drop * 0.5, edge + 0.022), (surface - drop + 0.02, edge + 0.024),
                    ]
                    addFall(rows.enumerated().map { i, row in
                        FallRow(left: SIMD3(px - 0.47, row.0, row.1), right: SIMD3(px + 0.47, row.0, row.1),
                                opacity: i == rows.count - 1 ? 0.7 : 1)
                    }, outward: SIMD3(0, 0, 1))
                }
            }
        }
        // The front tile's water funnels into the cliff's sluice and falls down its face.
        addSpout(from: worldZ(level.depth - 1) - 0.5, scale: scale)
    }

    /// A plank footbridge across the stream, walked east to west, its deck level with the terrace `top`.
    private func addFootbridge(at point: Point, top: Float) {
        let wood = painted(PaintedTextures.crate, key: "crate", roughness: 0.85)
        let dark = material(0x7A5434, roughness: 0.9)
        let bridge = SCNNode()
        bridge.simdPosition = SIMD3(worldX(point.x), top, worldZ(point.z))
        scene.rootNode.addChildNode(bridge)
        // Planks laid across the walkway, on two beams that rest on the banks.
        for side: Float in [-0.3, 0.3] {
            addBox(materials: [dark], size: SIMD3(1.08, 0.07, 0.08), at: SIMD3(0, -0.085, side), in: bridge)
        }
        for i in 0..<7 {
            addBox(materials: [wood], size: SIMD3(0.135, 0.05, 0.78),
                   at: SIMD3(-0.45 + Float(i) * 0.15, -0.025, 0), in: bridge)
        }
        // A low rail along each side.
        for side: Float in [-0.37, 0.37] {
            for x: Float in [-0.46, 0, 0.46] {
                addBox(materials: [dark], size: SIMD3(0.05, 0.26, 0.05), at: SIMD3(x, 0.13, side), in: bridge)
            }
            addBox(materials: [wood], size: SIMD3(1.0, 0.045, 0.06), at: SIMD3(0, 0.255, side), in: bridge)
        }
    }
}
