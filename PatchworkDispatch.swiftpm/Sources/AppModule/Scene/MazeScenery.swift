import Rules
import SceneKit

extension BoardScene {
    /// Hedge Maze: the 10×10 meadow island, a spiral of path between hedges, and a windmill turning
    /// in a clearing inside the spiral.
    func buildMaze() {
        addModel("meadow-cliff-10", at: .zero)
        buildMeadowGround()
        for z in 0..<level.depth {
            for x in 0..<level.width where level.tile(at: Point(x, z)) == "w" {
                addWindmill(at: SIMD3(worldX(x), 0, worldZ(z)))
            }
        }
    }
}
