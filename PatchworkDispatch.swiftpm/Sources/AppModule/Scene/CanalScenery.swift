import Rules
import SceneKit
#if canImport(UIKit)
import UIKit
#else
import Foundation
#endif

extension BoardScene {
    /// Canal Crossing: rock terraces either side of a canal, stairs, the arch, and a drawbridge the
    /// lever lowers.
    func buildCanal() {
        // The fitted cliff is authored around the board, so its origin is the world's.
        addModel("canal-cliff-flush-fit-v2", at: .zero)
        let canalX = worldX(2)
        addBox(materials: [waterMaterial(BoardScene.water, flow: BoardScene.canalFlow)], size: SIMD3(0.985, 0.08, 3.95),
               at: SIMD3(canalX, -0.26, -0.525))
        addSparkles(over: SIMD2(0.985, 3.95), at: SIMD3(canalX, -0.22, -0.525))
        // The cliff's carved sluice is narrow, so the canal tapers into it before the edge.
        addSpout(from: 1.35)

        let tread = painted(PaintedTextures.tread, key: "tread", roughness: 0.9)
        let riser = painted(PaintedTextures.riser, key: "riser", roughness: 0.95)
        let flank = painted(PaintedTextures.wall, key: "rock", roughness: 0.92)
        for z in 0..<level.depth {
            for x in 0..<level.width {
                let point = Point(x, z)
                guard let tile = level.tile(at: point), tile != "~", tile != "b" else { continue }
                let y = Float(level.height(at: point))
                let (px, pz) = (worldX(x), worldZ(z))
                switch tile {
                case "s":
                    // Five slabs, the tallest at the back, climbing toward the upper terrace.
                    for i in 0..<5 {
                        let h = 0.99 - Float(i) * 0.22
                        addBox(materials: [riser, flank, riser, flank, tread, tread], size: SIMD3(0.96, h + 0.6, 0.2),
                               at: SIMD3(px, (h - 0.6) / 2, pz - 0.4 + Float(i) * 0.2))
                    }
                    continue
                case "a":
                    addModel("canal-arch-fit", at: SIMD3(px, 0, pz))
                default:
                    addWallBlock(at: point, top: y - 0.16)
                }
                addSurfaceTile(at: point, top: y)
            }
        }
        // Foam streaks drifting along the canal with the water, back to the top once they reach the sluice.
        for z in [1, 3] {
            for dx: Float in [-0.29, 0.24] {
                let streak = addBox(color: 0x94D6D8, size: SIMD3(0.035, 0.008, 0.34),
                                    at: SIMD3(canalX + dx, -0.216, worldZ(z) + (dx > 0 ? 0.17 : -0.20)))
                spinners.append { seconds in
                    streak.simdPosition.z += seconds * BoardScene.canalFlow.y
                    if streak.simdPosition.z > 1.2 { streak.simdPosition.z -= 3.6 }
                }
            }
        }
        addDrawbridge(at: Point(2, 2)) { $0.bridgeDown }
        if let lever = level.lever { addLever(at: lever) { $0.bridgeDown } }
    }

    /// How fast the canal runs toward its sluice, in metres a second (x, z).
    static let canalFlow = SIMD2<Float>(0, 0.16)

    /// A drawbridge over the water tile `point`, crossed toward `across` (east by default) with its
    /// deck level with `top`: it hinges on the bank it is walked onto from and swings down across
    /// the water while `down` is true.
    func addDrawbridge(at point: Point, across: Direction = .east, top: Float = 0,
                       down: @escaping (SimState) -> Bool) {
        // Turned so the deck spans toward `across`, hinged on the side it is walked onto from.
        let base = SCNNode()
        base.simdPosition = SIMD3(worldX(point.x), top - 0.04, worldZ(point.z))
        base.simdEulerAngles.y = BoardScene.turn(toward: across) + .pi / 2
        scene.rootNode.addChildNode(base)
        let hinge = SCNNode()
        hinge.simdPosition = SIMD3(-0.49, 0, 0)
        base.addChildNode(hinge)
        addModel("canal-drawbridge-fit", at: .zero, in: hinge)
        followers.append { from, to, e in
            hinge.simdEulerAngles.z = 1.38 * (1 - BoardScene.blend(down(from), down(to), e))
        }
    }

    /// The lever on its plinth at the back left of `point`, and a lamp that turns from red to green
    /// as its bridge comes down (while `down` is true).
    func addLever(at point: Point, down isDown: @escaping (SimState) -> Bool) {
        let (lx, lz) = (worldX(point.x), worldZ(point.z))
        addBox(color: 0x675D4A, size: SIMD3(0.32, 0.10, 0.31), at: SIMD3(lx - 0.23, 0.056, lz - 0.26))
        let handle = SCNNode()
        handle.simdPosition = SIMD3(lx - 0.23, 0.116, lz - 0.26)
        scene.rootNode.addChildNode(handle)
        addBox(color: 0x41484A, size: SIMD3(0.055, 0.25, 0.055), at: SIMD3(0, 0.10, 0), in: handle)
        addBox(color: 0xD98B5A, size: SIMD3(0.13, 0.10, 0.12), at: SIMD3(0, 0.25, 0), in: handle)

        let bulb = SCNSphere(radius: 0.064)
        bulb.segmentCount = 12
        let glass = SCNMaterial()
        glass.lightingModel = .physicallyBased
        glass.roughness.contents = 0.87
        glass.metalness.contents = 0
        bulb.firstMaterial = glass
        let lamp = SCNNode(geometry: bulb)
        lamp.simdPosition = SIMD3(lx - 0.07, 0.085, lz - 0.29)
        scene.rootNode.addChildNode(lamp)

        let raised = UIColor(hex: 0xD5573D), lowered = UIColor(hex: 0x78C25F)
        followers.append { from, to, e in
            let down = BoardScene.blend(isDown(from), isDown(to), e)
            handle.simdEulerAngles.z = -0.43 + 0.87 * down
            glass.diffuse.contents = raised.mix(lowered, CGFloat(down))
        }
    }

    /// How far a switch has gone, 0 off to 1 on, partway through a step.
    private static func blend(_ from: Bool, _ to: Bool, _ e: Float) -> Float {
        let start: Float = from ? 1 : 0, end: Float = to ? 1 : 0
        return start + (end - start) * e
    }
}
