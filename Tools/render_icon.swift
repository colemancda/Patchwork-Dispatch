// Renders the app icon from the game's own models: the courier with a power cell on a small floating
// island, its stream spilling over the cliff, seen from the game's camera on its soft green sky.
//
//     swift Tools/render_icon.swift [out.png]
//
// Run from the repository root. Writes a 1024×1024 opaque PNG, by default into the app's icon set.
import AppKit
import Foundation
import SceneKit

let models = URL(fileURLWithPath: "PatchworkDispatch.swiftpm/Sources/AppModule/Resources/Models")
let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first
    ?? "PatchworkDispatch.swiftpm/Sources/AppModule/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let size = 1024

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

/// A model's nodes, under one holder.
func model(_ name: String) -> SCNNode {
    let scene = try! SCNScene(url: models.appendingPathComponent("\(name).usdz"))
    let holder = SCNNode()
    for child in scene.rootNode.childNodes { holder.addChildNode(child) }
    return holder
}

func bounds(_ node: SCNNode) -> (SIMD3<Float>, SIMD3<Float>) {
    let (low, high) = node.boundingBox
    return (SIMD3(Float(low.x), Float(low.y), Float(low.z)), SIMD3(Float(high.x), Float(high.y), Float(high.z)))
}

func box(_ hex: UInt32, _ size: SIMD3<Float>, at centre: SIMD3<Float>, roughness: Double = 0.4) -> SCNNode {
    let geometry = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: 0)
    let material = SCNMaterial()
    material.lightingModel = .physicallyBased
    material.diffuse.contents = color(hex)
    material.roughness.contents = roughness
    geometry.materials = [material]
    let node = SCNNode(geometry: geometry)
    node.simdPosition = centre
    return node
}

let scene = SCNScene()

// The island: the canal's 5×5 cliff, in the game's metres, shrunk so the courier stands tall on it.
let island = SCNNode()
island.simdScale = SIMD3(repeating: 0.5)
scene.rootNode.addChildNode(island)
island.addChildNode(model("canal-cliff-flush-fit-v2"))

/// A tile model stretched to a cell, its top at `top`, turned by quarter turns, as the game lays them.
func tile(_ name: String, x: Int, z: Int, top: Float, turns: Int) {
    let piece = model(name)
    let (low, high) = bounds(piece)
    let extent = high - low
    let size = SIMD3<Float>(1, 0.47, 1)
    piece.simdScale = size / extent
    let fit = SCNNode()
    fit.simdPosition = SIMD3(Float(x - 2), top - size.y, Float(z - 2))
    fit.simdEulerAngles.y = Float(turns) * .pi / 2
    fit.addChildNode(piece)
    island.addChildNode(fit)
}

// A path from the back corner to the front middle, grass elsewhere, and the stream's last tile.
let path: Set<[Int]> = [[0, 0], [0, 1], [1, 1], [1, 2], [2, 2], [3, 2], [3, 3]]
for z in 0..<5 {
    for x in 0..<5 where !(x == 2 && z == 4) {
        let isPath = path.contains([x, z])
        island.addChildNode(box(isPath ? 0xC9A377 : 0x88853A, SIMD3(1, 0.07, 1),
                                at: SIMD3(Float(x - 2), -0.087, Float(z - 2)), roughness: 0.9))
        tile(isPath ? "path-tile" : "grass-tile-retry", x: x, z: z, top: isPath ? -0.006 : 0.027, turns: (3 * x + z) % 4)
    }
}
for (x, z) in [(4, 0), (0, 4)] {
    let hedge = model("meadow-hedge-fit")
    hedge.simdPosition = SIMD3(Float(x - 2), 0, Float(z - 2))
    island.addChildNode(hedge)
}
// The stream runs out through the cliff's sluice and down its painted fall.
island.addChildNode(box(0x47AECA, SIMD3(0.985, 0.08, 0.9), at: SIMD3(0, -0.26, 1.95)))
island.addChildNode(box(0x47AECA, SIMD3(0.2, 0.08, 0.45), at: SIMD3(0, -0.26, 2.3)))

// The courier, at its game height beside the island's scale, facing the camera, with the cell.
let courier = SCNNode()
let skin = model("coral-courier-walk")
skin.enumerateHierarchy { node, _ in
    for key in node.animationKeys { node.animationPlayer(forKey: key)?.stop() }
}
courier.addChildNode(skin)
courier.simdScale = SIMD3(repeating: 1.5)
courier.simdPosition = SIMD3(-0.1, 0.02, 0.15)
courier.simdEulerAngles.y = .pi / 4
scene.rootNode.addChildNode(courier)
let cell = model("battery-cell-fit")
cell.simdScale = SIMD3(repeating: 1.3)
cell.simdPosition = SIMD3(0.7, 0.0, -0.38)
scene.rootNode.addChildNode(cell)

// The game's light: a warm sky over an olive ground, and a low sun from the back left.
let environment = NSImage(size: NSSize(width: 64, height: 32), flipped: true) { rect in
    NSGradient(colors: [color(0xFFF6DD), color(0xC4C1A9), color(0x898C75)])!.draw(in: rect, angle: 90)
    return true
}
scene.lightingEnvironment.contents = environment
scene.lightingEnvironment.intensity = 1.1
let sun = SCNNode()
sun.light = SCNLight()
sun.light!.type = .directional
sun.light!.color = color(0xFFEDCE)
sun.light!.intensity = 1150
sun.simdPosition = SIMD3(-4, 9, 5)
sun.simdLook(at: .zero)
scene.rootNode.addChildNode(sun)

// The sky behind: the game's pale green, a touch deeper at the foot.
scene.background.contents = NSImage(size: NSSize(width: 8, height: 256), flipped: false) { rect in
    NSGradient(colors: [color(0xB9D7BE), color(0xE4F0E2)])!.draw(in: rect, angle: 90)
    return true
}

let camera = SCNNode()
camera.camera = SCNCamera()
camera.camera!.usesOrthographicProjection = true
camera.camera!.orthographicScale = 2.2
camera.camera!.zNear = 0.1
camera.camera!.zFar = 60
camera.simdPosition = SIMD3(8, 6.4, 8)
camera.simdLook(at: SIMD3(0, -0.8, 0), up: SIMD3(0, 1, 0), localFront: SCNNode.simdLocalFront)
scene.rootNode.addChildNode(camera)

let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
renderer.scene = scene
renderer.pointOfView = camera
let image = renderer.snapshot(atTime: 0, with: CGSize(width: size, height: size), antialiasingMode: .multisampling4X)

// Flatten onto an opaque bitmap: app icons may not have an alpha channel.
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.draw(image.cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: CGRect(x: 0, y: 0, width: size, height: size))
let flat = NSBitmapImageRep(cgImage: context.makeImage()!)
try! flat.representation(using: .png, properties: [:])!.write(to: output)
print("Wrote \(output.path)")
