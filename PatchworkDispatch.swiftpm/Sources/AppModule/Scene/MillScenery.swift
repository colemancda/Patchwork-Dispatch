import Rules
import SceneKit

extension BoardScene {
    /// Windmill Bridges: the canal's cliff grown to a 7×7 meadow, cut by three canals that run from
    /// the back to the front, each with a drawbridge and its lever, and a windmill turning at the back.
    /// The middle canal leaves through the cliff's sluice; the outer two spill over the front edge.
    /// Twin Bridges is built the same way, with its drawbridges in pairs and no levers.
    func buildMill() {
        // At 1.4 times its size the 5×5 cliff's edges meet the 7×7 board's.
        let scale: Float = 1.4
        let cliff = addModel("canal-cliff-flush-fit-v2", at: .zero)
        cliff.simdScale = SIMD3(repeating: scale)

        let water = waterMaterial(BoardScene.water, flow: BoardScene.canalFlow)
        let stone = material(0x8C8474, roughness: 0.9)
        let surface: Float = -0.22
        for x in 0..<level.width where level.tile(at: Point(x, 0)) == "~" {
            let px = worldX(x)
            // The middle canal's front tile narrows into the sluice instead.
            let toSluice = px == 0
            let length = Float(level.depth) - (toSluice ? 1 : 0)
            let centreZ = worldZ(0) - 0.5 + length / 2
            for z in 0..<Int(length) { addWallBlock(at: Point(x, z), top: -0.30) }
            addBox(materials: [water], size: SIMD3(0.985, 0.08, length), at: SIMD3(px, -0.26, centreZ))
            addSparkles(over: SIMD2(0.985, length), at: SIMD3(px, surface, centreZ))
            // A stone headwall where the canal begins at the back of the meadow.
            addBox(materials: [stone], size: SIMD3(0.985, 0.2, 0.08), at: SIMD3(px, -0.2, worldZ(0) - 0.46))
            if toSluice { continue }
            // The outer canals tip over the front edge and fall down the cliff.
            let edge = worldZ(level.depth - 1) + 0.5
            let rows: [(Float, Float)] = [
                (surface + 0.005, edge - 0.03), (surface - 0.01, edge + 0.004), (surface - 0.08, edge + 0.025),
                (surface - 0.5, edge + 0.05), (surface - 1.1, edge + 0.06),
            ]
            addFall(rows.enumerated().map { i, row in
                FallRow(left: SIMD3(px - 0.47, row.0, row.1), right: SIMD3(px + 0.47, row.0, row.1),
                        opacity: i == rows.count - 1 ? 0 : 1)
            }, outward: SIMD3(0, 0, 1))
        }
        addSpout(from: worldZ(level.depth - 1) - 0.5, scale: scale)

        for z in 0..<level.depth {
            for x in 0..<level.width {
                let point = Point(x, z)
                guard let tile = level.tile(at: point), tile != "~", tile != "b" else { continue }
                addWallBlock(at: point, top: -0.16)
                addSurfaceTile(at: point, top: 0)
                let centre = SIMD3(worldX(x), 0, worldZ(z))
                if tile == "#" { addModel("meadow-hedge-fit", at: centre) }
                if tile == "w" { addWindmill(at: centre) }
            }
        }

        for bridge in level.bridges {
            addDrawbridge(at: bridge) { !$0.raised.contains(bridge) }
        }
        for (lever, bridge) in level.bridgeLevers {
            addLever(at: lever) { !$0.raised.contains(bridge) }
        }
    }

    /// The meadow's windmill, its sails turning on their hub.
    func addWindmill(at centre: SIMD3<Float>) {
        addModel("meadow-windmill-body", at: centre)
        let hub = SCNNode()
        hub.simdPosition = centre + SIMD3(0, 0.9029, 0.3207)
        scene.rootNode.addChildNode(hub)
        addModel("meadow-windmill-sails", at: .zero, in: hub)
        spinners.append { seconds in
            hub.simdEulerAngles.z -= seconds * 0.6
        }
    }
}
