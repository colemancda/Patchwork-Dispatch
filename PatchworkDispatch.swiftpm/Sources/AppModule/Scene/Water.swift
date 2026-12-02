import SceneKit
#if canImport(UIKit)
import UIKit
#else
import Foundation
#endif

/// Moving water, made the way Learn to Code's worlds make theirs: the surface's texture is laid in
/// world space and wobbles over time in the shader, glints come and go on top, and falls are
/// sheets whose streaks slide downward, with spray where they leave the lip and mist where they end.
extension BoardScene {
    /// A water surface coloured `color`, drifting at `flow` metres a second (x, z) as well as rippling.
    func waterMaterial(_ color: UInt32, flow: SIMD2<Float> = .zero) -> SCNMaterial {
        cachedMaterial("water-\(String(color, radix: 16))-\(flow.x)-\(flow.y)") { material in
            material.diffuse.contents = WaterTextures.surface(color)
            material.normal.contents = WaterTextures.normal
            material.normal.intensity = 0.8
            for property in [material.diffuse, material.normal] {
                property.wrapS = .repeat
                property.wrapT = .repeat
                property.mipFilter = .linear
            }
            material.roughness.contents = 0.2
            // One tile of texture covers 1.4 metres; it slides with the flow and sways a little.
            let scale: Float = 1 / 1.4
            material.shaderModifiers = [.geometry: """
                float4 world = scn_node.modelTransform * _geometry.position;
                float t = scn_frame.time;
                float sway = sin(1.2 * t + world.x * 2.0 + world.z) * 0.05;
                _geometry.texcoords[0] = (world.xz - float2(\(glsl(flow.x)), \(glsl(flow.y))) * t) * \(glsl(scale)) + sway;
                """]
        }
    }

    /// Glints that wink on and off across a stretch of water `size` (x, z) wide, its surface at `centre`.
    @discardableResult
    func addSparkles(over size: SIMD2<Float>, at centre: SIMD3<Float>) -> SCNNode {
        let system = SCNParticleSystem()
        system.particleImage = WaterTextures.sparkle
        system.emitterShape = SCNBox(width: CGFloat(size.x * 0.92), height: 0.001, length: CGFloat(size.y * 0.92), chamferRadius: 0)
        system.birthLocation = .volume
        system.birthRate = CGFloat(max(1, size.x * size.y * 5))
        system.particleLifeSpan = 1.3
        system.particleLifeSpanVariation = 0.5
        system.particleSize = 0.028
        system.particleSizeVariation = 0.02
        system.particleVelocity = 0
        system.particleColor = UIColor(white: 1, alpha: 0.85)
        system.blendMode = .additive
        system.isLightingEnabled = false
        system.orientationMode = .billboardScreenAligned
        system.warmupDuration = 2
        system.propertyControllers = [
            .opacity: controller([0, 1, 1, 0], times: [0, 0.3, 0.55, 1]),
            .size: controller([0.3, 1, 0.3], times: [0, 0.5, 1]),
        ]
        let node = SCNNode()
        node.simdPosition = centre + SIMD3(0, 0.012, 0)
        node.addParticleSystem(system)
        scene.rootNode.addChildNode(node)
        return node
    }

    // MARK: - Falls

    /// One row across a fall: its left and right edges, and how opaque it is there.
    struct FallRow {
        var left: SIMD3<Float>
        var right: SIMD3<Float>
        var opacity: Float = 1
        /// A tint over the texture, as red, green and blue from 0 to 1.
        var color: SIMD3<Float> = .one
    }

    /// A falling sheet through `rows`, top to bottom: a translucent body with brighter streaks over
    /// it, both sliding down, spray at the top and mist at the bottom. `outward` is the way the face
    /// it runs down looks, so the layers sit just in front of one another.
    func addFall(_ rows: [FallRow], outward: SIMD3<Float>, spray: Bool = true, in parent: SCNNode? = nil) {
        let parent = parent ?? scene.rootNode
        let body = ribbon(rows, image: WaterTextures.fall, speed: 0.55, repeatsAcross: 1, offset: outward * 0.004)
        let streaks = ribbon(rows, image: WaterTextures.streaks, speed: 1.1, repeatsAcross: 1.6, offset: outward * 0.009)
        parent.addChildNode(body)
        parent.addChildNode(streaks)
        guard spray, let top = rows.first, let bottom = rows.last else { return }
        addSpray(across: top, outward: outward, in: parent)
        addMist(across: bottom, outward: outward, in: parent)
    }

    /// Droplets thrown off a fall's lip, across `row`.
    func addSpray(across row: FallRow, outward: SIMD3<Float>, in parent: SCNNode? = nil) {
        let drops = SCNParticleSystem()
        drops.particleImage = WaterTextures.puff
        drops.emitterShape = SCNBox(width: CGFloat(simd_length(row.right - row.left)), height: 0.01, length: 0.01, chamferRadius: 0)
        drops.birthRate = 14
        drops.particleLifeSpan = 0.55
        drops.particleLifeSpanVariation = 0.15
        drops.particleSize = 0.016
        drops.particleSizeVariation = 0.01
        drops.emittingDirection = SCNVector3(outward * 0.8 + SIMD3(0, -0.4, 0))
        drops.spreadingAngle = 25
        drops.particleVelocity = 0.55
        drops.particleVelocityVariation = 0.2
        drops.acceleration = SCNVector3(0, -2.4, 0)
        drops.stretchFactor = 0.05
        drops.particleColor = UIColor(white: 1, alpha: 0.7)
        drops.isLightingEnabled = false
        drops.propertyControllers = [.opacity: controller([0, 1, 1, 0], times: [0, 0.12, 0.75, 1])]
        let lip = SCNNode()
        lip.simdPosition = (row.left + row.right) / 2 + outward * 0.03
        lip.simdOrientation = BoardScene.facing(row)
        lip.addParticleSystem(drops)
        (parent ?? scene.rootNode).addChildNode(lip)
    }

    /// Mist where a fall thins away under the island, across `row`.
    func addMist(across row: FallRow, outward: SIMD3<Float>, in parent: SCNNode? = nil) {
        let mist = SCNParticleSystem()
        mist.particleImage = WaterTextures.puff
        mist.emitterShape = SCNBox(width: CGFloat(simd_length(row.right - row.left) + 0.1), height: 0.05, length: 0.05, chamferRadius: 0)
        mist.birthRate = 7
        mist.particleLifeSpan = 1.8
        mist.particleLifeSpanVariation = 0.5
        mist.particleSize = 0.12
        mist.particleSizeVariation = 0.05
        mist.emittingDirection = SCNVector3(outward * 0.5 + SIMD3(0, -1, 0))
        mist.spreadingAngle = 40
        mist.particleVelocity = 0.18
        mist.particleVelocityVariation = 0.08
        mist.particleColor = UIColor(hex: 0xE4F4F1).withAlphaComponent(0.5)
        mist.isLightingEnabled = false
        mist.blendMode = .alpha
        mist.sortingMode = .distance
        mist.propertyControllers = [
            .opacity: controller([0, 1, 0], times: [0, 0.25, 1]),
            .size: controller([0.6, 1.4, 2.4], times: [0, 0.5, 1]),
        ]
        let foot = SCNNode()
        foot.simdPosition = (row.left + row.right) / 2 + outward * 0.05
        foot.simdOrientation = BoardScene.facing(row)
        foot.addParticleSystem(mist)
        (parent ?? scene.rootNode).addChildNode(foot)
    }

    /// The turn that lays an emitter's width (its x) along `row`.
    private static func facing(_ row: FallRow) -> simd_quatf {
        simd_quatf(from: SIMD3(1, 0, 0), to: simd_normalize(row.right - row.left))
    }

    /// A strip through `rows` textured with `image`, which slides down it at `speed` metres a second.
    func ribbon(_ rows: [FallRow], image: UIImage, speed: Float, repeatsAcross: Float,
                        offset: SIMD3<Float>) -> SCNNode {
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], uvs: [CGPoint] = [], colors: [SIMD4<Float>] = []
        var indices: [Int32] = []
        // The texture repeats every 0.9 metres down the fall, measured along its middle.
        var down: Float = 0
        for (i, row) in rows.enumerated() {
            if i > 0 {
                let before = rows[i - 1]
                down += simd_length((row.left + row.right) / 2 - (before.left + before.right) / 2)
            }
            let next = rows[min(i + 1, rows.count - 1)], previous = rows[max(i - 1, 0)]
            let along = simd_normalize((next.left + next.right) / 2 - (previous.left + previous.right) / 2)
            let normal = simd_normalize(simd_cross(row.right - row.left, along))
            for (side, point) in [(Float(0), row.left), (Float(1), row.right)] {
                vertices.append(SCNVector3(point + offset))
                normals.append(SCNVector3(normal))
                uvs.append(CGPoint(x: CGFloat(side * repeatsAcross), y: CGFloat(down / 0.9)))
                colors.append(SIMD4(row.color, row.opacity))
            }
            if i > 0 {
                let k = Int32((i - 1) * 2)
                indices += [k, k + 2, k + 1, k + 1, k + 2, k + 3]
            }
        }
        let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(data: colorData, semantic: .color, vectorCount: colors.count,
                                            usesFloatComponents: true, componentsPerVector: 4,
                                            bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                            dataStride: MemoryLayout<SIMD4<Float>>.stride)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals),
                                             SCNGeometrySource(textureCoordinates: uvs), colorSource],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.diffuse.wrapS = .repeat
        material.diffuse.wrapT = .repeat
        material.diffuse.mipFilter = .linear
        material.isDoubleSided = true
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.shaderModifiers = [.geometry: "_geometry.texcoords[0].y -= scn_frame.time * \(glsl(speed / 0.9));"]
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.renderingOrder = 10
        return node
    }

    /// The fall painted on the front of the 5×5 island's cliff, under its sluice, at `scale` times
    /// the island's size. Measured from the model: the water curls over the lip and runs down the
    /// carved groove, widest a metre below the top.
    func addSluiceFall(scale: Float = 1) {
        // (height, left, right, face) in the unscaled cliff's metres, centred on the sluice.
        let profile: [(Float, Float, Float, Float)] = [
            (-0.219, -0.10, 0.10, 2.500), (-0.25, -0.10, 0.10, 2.585), (-0.30, -0.10, 0.10, 2.665),
            (-0.36, -0.10, 0.10, 2.745), (-0.43, -0.10, 0.10, 2.790), (-0.85, -0.10, 0.10, 2.795),
            (-0.93, -0.18, 0.20, 2.795), (-1.20, -0.20, 0.18, 2.795), (-1.50, -0.16, 0.16, 2.795),
            (-1.80, -0.12, 0.12, 2.795), (-2.15, -0.13, 0.10, 2.795), (-2.50, -0.15, 0.09, 2.795),
            (-2.80, -0.20, 0.10, 2.795), (-3.10, -0.17, 0.12, 2.800), (-3.42, -0.12, 0.02, 2.805),
        ]
        let rows = profile.enumerated().map { i, row in
            let (y, left, right, face) = row
            return FallRow(left: SIMD3(left, y, face) * scale, right: SIMD3(right, y, face) * scale,
                           opacity: i == profile.count - 1 ? 0 : (i >= profile.count - 3 ? 0.6 : 1))
        }
        addFall(rows, outward: SIMD3(0, 0, 1))
    }

    func controller(_ values: [Double], times: [Double]) -> SCNParticlePropertyController {
        let animation = CAKeyframeAnimation()
        animation.values = values
        animation.keyTimes = times.map { NSNumber(value: $0) }
        return SCNParticlePropertyController(animation: animation)
    }

    /// A number written for a shader.
    private func glsl(_ value: Float) -> String { String(format: "%.4f", value) }
}
