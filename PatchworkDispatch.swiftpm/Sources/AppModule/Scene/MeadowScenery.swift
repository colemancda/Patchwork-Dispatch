import Rules
import SceneKit

extension BoardScene {
    /// Windmill Steps: the canal's cliff, a stream leaving through its spout, hedges, and a windmill
    /// whose sails keep turning.
    func buildMeadow() {
        addModel("canal-cliff-flush-fit-v2", at: .zero)
        // The stream tile sits at the front of the island and narrows into the cliff's spout.
        addBox(materials: [waterMaterial(BoardScene.water, flow: BoardScene.canalFlow)], size: SIMD3(0.985, 0.08, 0.2),
               at: SIMD3(worldX(2), -0.26, 1.6))
        addSpout(from: 1.6)
        buildMeadowGround()

        // The windmill stands on the back corner; its sails are their own model, centred on the hub.
        let corner = SIMD3(worldX(0), Float(0), worldZ(0))
        addModel("meadow-windmill-body", at: corner)
        let hub = SCNNode()
        hub.simdPosition = corner + SIMD3(0, 0.9029, 0.3207)
        scene.rootNode.addChildNode(hub)
        addModel("meadow-windmill-sails", at: .zero, in: hub)
        spinners.append { seconds in
            hub.simdEulerAngles.z -= seconds * 0.6
        }
    }
}
