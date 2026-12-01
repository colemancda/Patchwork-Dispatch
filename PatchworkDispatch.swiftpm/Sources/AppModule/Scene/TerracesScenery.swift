import Rules
import SceneKit

extension BoardScene {
    /// Stitch Terraces: the canal's cliff grown to an 8×8 island, four rock terraces, three flights
    /// of stairs and hedges.
    func buildTerraces() {
        let cliff = addModel("canal-cliff-flush-fit-v2", at: .zero)
        cliff.simdScale = SIMD3(repeating: 1.62)
        addSluiceFall(scale: 1.62)

        for z in 0..<level.depth {
            for x in 0..<level.width {
                addTerrace(at: Point(x, z))
            }
        }
    }

    /// A terraced level's tile: a flight of stairs, or rock topped with grass or path and perhaps a hedge.
    func addTerrace(at point: Point) {
        let tread = painted(PaintedTextures.tread, key: "tread", roughness: 0.9)
        let riser = painted(PaintedTextures.riser, key: "riser", roughness: 0.95)
        let flank = painted(PaintedTextures.wall, key: "rock", roughness: 0.92)
        let rise = Float(Level.terraceRise)
        let (x, z) = (point.x, point.z)
        if let stair = level.stair(at: point) {
            let low = Float(stair.low) * rise
            addWallBlock(at: point, top: low - 0.16)
            // Six slab steps rising toward the stair's high side, which is local -z.
            let flight = SCNNode()
            flight.simdPosition = SIMD3(worldX(x), low, worldZ(z))
            flight.simdEulerAngles.y = BoardScene.turn(toward: stair.rises)
            scene.rootNode.addChildNode(flight)
            let count = 6, total = rise - 0.03
            for i in 0..<count {
                let h = Float(i + 1) * total / Float(count)
                addBox(materials: [riser, flank, riser, flank, tread, tread],
                       size: SIMD3(0.97, h + 0.5, 1 / Float(count) + 0.004),
                       at: SIMD3(0, (h - 0.5) / 2, 0.5 - (Float(i) + 0.5) / Float(count)), in: flight)
            }
            return
        }
        let y = Float(level.height(at: point))
        addWallBlock(at: point, top: y - 0.16)
        addSurfaceTile(at: point, top: y)
        if level.hedges.contains(point) {
            addModel("meadow-hedge-fit", at: SIMD3(worldX(x), y, worldZ(z)))
        }
    }

    /// The turn about y that points local -z toward `direction`.
    static func turn(toward direction: Direction) -> Float {
        switch direction {
        case .north: 0
        case .west: .pi / 2
        case .south: .pi
        case .east: -.pi / 2
        }
    }
}
