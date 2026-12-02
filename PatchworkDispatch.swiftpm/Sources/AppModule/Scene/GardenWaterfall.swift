import SceneKit
#if canImport(UIKit)
import UIKit
#else
import Foundation
#endif

extension BoardScene {
    /// Garden Workshop's waterfall, from the web build: water runs along a channel carved in the
    /// cliff's east side, curls over a stone lip and falls down the face. A body coloured from the
    /// lip's moss green to pale water, four lighter runs over it, and a few flecks of foam at the bend.
    func addGardenWaterfall() {
        let holder = SCNNode()
        holder.simdPosition = SIMD3(2.94, -0.675, 0.055)
        scene.rootNode.addChildNode(holder)

        let course: [SIMD3<Float>] = [
            SIMD3(-0.43, 0, 0), SIMD3(-0.18, -0.003, 0), SIMD3(0.014, -0.039, 0), SIMD3(0.044, -0.20, 0),
            SIMD3(0.022, -0.52, 0.009), SIMD3(-0.078, -1.29, 0.023), SIMD3(-0.14, -2.30, 0.05),
        ]
        let lip = SIMD3<Float>(0x65, 0x94, 0x91) / 255

        /// The rows of one run: `centre` and `width` across the fall (z), from `start` to `end` of
        /// the course, its colour easing from the lip's to `light`.
        func rows(centre: Float, width: Float, start: Float, end: Float, offset: Float, light: UInt32,
                  opacity: Float) -> [FallRow] {
            let water = SIMD3<Float>(Float((light >> 16) & 0xFF), Float((light >> 8) & 0xFF), Float(light & 0xFF)) / 255
            let segments = 58
            return (0...segments).map { i in
                let u = Float(i) / Float(segments), t = start + (end - start) * u
                let taper = smoothstep(u, 0, 0.055) * (1 - smoothstep(u, 0.78, 1) * 0.94)
                let point = BoardScene.catmullRom(course, t)
                let wave = sin(t * 16 + offset * 3) * 0.007
                var color = lip + (water - lip) * smoothstep(t, 0.13, 0.44)
                color *= 0.94 + 0.075 * sin(t * 8 + offset)
                let lift = 1 - smoothstep(t, 0.21, 0.46)
                let edges = [Float(-1), 1].map { side -> SIMD3<Float> in
                    let z = centre + wave + side * width * taper / 2
                    return SIMD3(point.x + offset * 0.004 * (1 - lift) - 0.18 * z * z,
                                 point.y + offset * 0.004 * lift, point.z + z)
                }
                // The runs fade out where they thin to nothing at the foot.
                return FallRow(left: edges[0], right: edges[1], opacity: opacity * (1 - smoothstep(u, 0.85, 1)), color: color)
            }
        }

        // The body slides slower than the runs on it, so the fall seems to have depth.
        holder.addChildNode(ribbon(rows(centre: 0, width: 0.34, start: 0, end: 1, offset: 0, light: 0x6CB4BF, opacity: 1),
                                   image: WaterTextures.sheet, speed: 0.45, repeatsAcross: 1, offset: .zero))
        for (centre, width, start, end, offset, light, opacity) in [
            (Float(-0.102), Float(0.044), Float(0.19), Float(0.84), Float(1), UInt32(0xB1D7D4), Float(0.72)),
            (-0.027, 0.028, 0.23, 0.96, 2, 0xCCEDE8, 0.76),
            (0.045, 0.045, 0.19, 0.92, 3, 0x94CBD0, 0.72),
            (0.106, 0.020, 0.32, 0.79, 4, 0xBFDFDC, 0.68),
        ] {
            holder.addChildNode(ribbon(rows(centre: centre, width: width, start: start, end: end, offset: offset,
                                            light: light, opacity: opacity),
                                       image: WaterTextures.streaks, speed: 0.9 + offset * 0.08, repeatsAcross: 1,
                                       offset: SIMD3(0.003, 0, 0)))
        }

        // Flattened flecks of foam follow the bend.
        let pale = material(0xDFF0DD), soft = material(0xB8D9CF)
        for (t, z, along, across, isPale) in [
            (Float(0.303), Float(-0.090), Float(0.023), Float(0.018), false), (0.326, -0.043, 0.031, 0.024, true),
            (0.336, 0.038, 0.022, 0.025, true), (0.351, 0.088, 0.025, 0.018, false),
            (0.377, -0.079, 0.022, 0.017, true), (0.396, 0.016, 0.030, 0.015, false),
            (0.426, 0.058, 0.019, 0.014, true),
        ] {
            let point = BoardScene.catmullRom(course, t)
            let tangent = simd_normalize(BoardScene.catmullRom(course, t + 0.001) - BoardScene.catmullRom(course, t - 0.001))
            let sphere = SCNSphere(radius: 1)
            sphere.segmentCount = 10
            sphere.materials = [isPale ? pale : soft]
            let fleck = SCNNode(geometry: sphere)
            fleck.simdPosition = SIMD3(point.x - tangent.y * 0.023, point.y + tangent.x * 0.023, point.z + z)
            fleck.simdEulerAngles.z = atan2(tangent.y, tangent.x)
            fleck.simdScale = SIMD3(along, 0.007, across)
            holder.addChildNode(fleck)
        }

        // Spray where it tips over the lip, mist where it ends.
        let top = BoardScene.catmullRom(course, 0.3), foot = BoardScene.catmullRom(course, 0.97)
        addSpray(across: FallRow(left: top + SIMD3(0, 0, -0.15), right: top + SIMD3(0, 0, 0.15)),
                 outward: SIMD3(1, 0, 0), in: holder)
        addMist(across: FallRow(left: foot + SIMD3(0, 0, -0.05), right: foot + SIMD3(0, 0, 0.05)),
                outward: SIMD3(1, 0, 0), in: holder)
    }

    /// A point `t` (0 to 1) along a Catmull-Rom curve through `points`, each span an equal share of t.
    static func catmullRom(_ points: [SIMD3<Float>], _ t: Float) -> SIMD3<Float> {
        let spans = Float(points.count - 1)
        let s = min(max(t, 0), 1) * spans
        let i = min(Int(s), points.count - 2), f = s - Float(i)
        let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
        let f2 = f * f, f3 = f2 * f
        return 0.5 * ((2 * p1) + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f2 + (3 * p1 - p0 - 3 * p2 + p3) * f3)
    }
}

private func smoothstep(_ x: Float, _ low: Float, _ high: Float) -> Float {
    let t = min(max((x - low) / (high - low), 0), 1)
    return t * t * (3 - 2 * t)
}
