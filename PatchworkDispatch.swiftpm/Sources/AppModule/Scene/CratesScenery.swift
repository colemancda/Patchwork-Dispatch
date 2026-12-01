import Rules
import SceneKit

extension BoardScene {
    /// Crate Quay: the 8×8 island with a channel of water across it, hedges, and crates that slide
    /// when pushed and become planks when they sink.
    func buildCrates() {
        let cliff = addModel("canal-cliff-flush-fit-v2", at: .zero)
        cliff.simdScale = SIMD3(repeating: 1.62)
        addSluiceFall(scale: 1.62)

        // Still water: it ripples, but goes nowhere.
        let water = waterMaterial(0x3AA3BB)
        let bedrock = painted(PaintedTextures.wall, key: "rock", roughness: 0.92)
        let wood = painted(PaintedTextures.crate, key: "crate", roughness: 0.85)
        var planks: [Point: SCNNode] = [:]
        var glints: [Point: SCNNode] = [:]
        for z in 0..<level.depth {
            for x in 0..<level.width {
                let point = Point(x, z)
                let (px, pz) = (worldX(x), worldZ(z))
                guard let tile = level.tile(at: point) else { continue }
                if tile == "~" {
                    // Sunken water below the quay's edge, with rock beneath it.
                    addBox(materials: [water], size: SIMD3(0.99, 0.1, 0.99), at: SIMD3(px, -0.12, pz))
                    glints[point] = addSparkles(over: SIMD2(0.99, 0.99), at: SIMD3(px, -0.07, pz))
                    addBox(materials: [bedrock], size: SIMD3(0.99, 0.3, 0.99), at: SIMD3(px, -0.32, pz))
                    // A plank that shows once a crate has sunk here.
                    let plank = addBox(materials: [wood], size: SIMD3(0.97, 0.14, 0.97), at: SIMD3(px, -0.075, pz))
                    plank.isHidden = true
                    planks[point] = plank
                    continue
                }
                addWallBlock(at: point, top: -0.16, bottom: -0.84)
                addSurfaceTile(at: point, top: 0)
                if tile == "#" {
                    addModel("meadow-hedge-fit", at: SIMD3(px, 0, pz))
                }
            }
        }

        let crates = level.crates.map { _ in
            addBox(materials: [wood], size: SIMD3(repeating: 0.78), at: .zero)
        }
        followers.append { [unowned self] from, to, e in
            // A crate is pushed the way the courier moved, and slides into the water before it sinks.
            let push = (x: to.position.x - from.position.x, z: to.position.z - from.position.z)
            for (i, node) in crates.enumerated() {
                guard let start = from.crates[i] else { node.isHidden = true; continue }
                let end = to.crates[i] ?? Point(start.x + push.x, start.z + push.z)
                node.isHidden = e >= 1 && to.crates[i] == nil
                node.simdPosition = SIMD3(worldX(start.x) + Float(end.x - start.x) * e, 0.39,
                                          worldZ(start.z) + Float(end.z - start.z) * e)
            }
            for (point, plank) in planks {
                plank.isHidden = !(to.filled.contains(point) && (e >= 1 || from.filled.contains(point)))
                glints[point]?.isHidden = !plank.isHidden
            }
        }
    }
}
