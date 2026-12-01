import SceneKit
import Rules
import UIKit

/// The 3D board for one level: terrain, the power cell, the socket and the courier, seen from a
/// fixed orthographic camera. Distances are metres; one board tile is one metre.
@MainActor
final class BoardScene {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    let level: Level

    private let models = ModelLibrary.shared
    private let courier = SCNNode()
    private let shadow: SCNNode
    private let battery = SCNNode()
    private var materials: [String: SCNMaterial] = [:]

    /// The background behind the island.
    static let sky = UIColor(hex: 0xDCEADD)

    init(level: Level) {
        self.level = level
        shadow = SCNNode(geometry: SCNCylinder(radius: 0.29, height: 0.007))
        shadow.scale = SCNVector3(1, 1, 0.76)

        scene.background.contents = BoardScene.sky
        addCamera()
        addLights()
        switch level.id {
        case .garden:
            buildGarden()
        default:
            // The other levels' scenery arrives in later phases; until then they get plain tiles.
            buildPlainTiles()
        }
        addSocket()
        addBattery()
        addCourier()
        show(from: SimState(level: level), to: SimState(level: level), progress: 1)
    }

    // MARK: - Coordinates

    /// The world position of the centre of a tile's walking surface.
    func position(of point: Point) -> SIMD3<Float> {
        SIMD3(worldX(point.x), Float(level.height(at: point)), worldZ(point.z))
    }

    func worldX(_ x: Int) -> Float { Float(x) - Float(level.width - 1) / 2 }
    func worldZ(_ z: Int) -> Float { Float(z) - Float(level.depth - 1) / 2 }

    private var isLarge: Bool { level.width > 5 }

    // MARK: - Camera and light

    private func addCamera() {
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.zNear = 0.1
        camera.zFar = 60
        cameraNode.camera = camera
        cameraNode.simdPosition = SIMD3(8, 6.4, 8)
        cameraNode.simdLook(at: SIMD3(0, isLarge ? -2.6 : -1.6, 0))
        scene.rootNode.addChildNode(cameraNode)
    }

    private var cameraBase: simd_float4x4 = matrix_identity_float4x4

    /// Fits the board into `board`, a rectangle within a view of `viewSize` points: the board's span
    /// fills the rectangle's shorter side and sits at its centre, though the view draws around it.
    func frame(viewSize: CGSize, board: CGRect) {
        guard viewSize.width > 0, viewSize.height > 0, board.width > 0, board.height > 0 else { return }
        let span = isLarge ? 13.4 : 8.7
        let pointsPerMetre = max(1, min(board.width / span, board.height / span))
        let metresPerPoint = Float(1 / pointsPerMetre)
        cameraNode.camera?.orthographicScale = Double(viewSize.height) / pointsPerMetre / 2
        cameraNode.simdPosition = SIMD3(8, 6.4, 8)
        cameraNode.simdLook(at: SIMD3(0, isLarge ? -2.6 : -1.6, 0))
        // Shift the camera sideways so the board's centre lands on the rectangle's centre.
        let dx = Float(board.midX - viewSize.width / 2) * metresPerPoint
        let dy = Float(board.midY - viewSize.height / 2) * metresPerPoint
        cameraNode.simdLocalTranslate(by: SIMD3(-dx, dy, 0))
    }

    /// The web build's soft morning light: a warm sky above an olive ground, and a low sun from the
    /// back left.
    private func addLights() {
        scene.lightingEnvironment.contents = BoardScene.hemisphere(
            sky: UIColor(hex: 0xFFF6DD), ground: UIColor(hex: 0x898C75))
        scene.lightingEnvironment.intensity = 1.05

        let sun = SCNLight()
        sun.type = .directional
        sun.color = UIColor(hex: 0xFFEDCE)
        sun.intensity = 1050
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.simdPosition = SIMD3(-4, 9, 5)
        sunNode.simdLook(at: .zero)
        scene.rootNode.addChildNode(sunNode)
    }

    /// An environment map that is `sky` above the horizon and `ground` below, blended near it, like
    /// three.js's hemisphere light.
    static func hemisphere(sky: UIColor, ground: UIColor) -> CGImage {
        let width = 64, height = 32
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height),
                                               format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
        let image = renderer.image { context in
            let colors = [sky.cgColor, sky.mix(ground, 0.5).cgColor, ground.cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.5, 1])!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        }
        return image.cgImage!
    }

    // MARK: - Garden Workshop

    /// Near-white tints per grass tile, close enough that the variation does not redraw the grid.
    private static let grassTints: [[UInt32]] = [
        [0xEEF7FB, 0xF4F9FF, 0xF8FCFF, 0xFFFDF4, 0xFBFCF8],
        [0xF2F8FC, 0xF8FBFF, 0xFFFEF7, 0xF9FCFF, 0xEFF8FF],
        [0xF7FAFF, 0xFAFFFE, 0xFFFEF7, 0xFAFCFB, 0xEDF6FA],
        [0xFFFDF3, 0xFAFBF7, 0xF4FBFB, 0xEFF8FC, 0xEFF8FC],
    ]

    private func buildGarden() {
        // The cliff's origin is the centre of the board's support top.
        let cliff = models.node("garden-cliff-flush-fit")
        cliff.simdPosition = SIMD3(0, -0.14, 0)
        scene.rootNode.addChildNode(cliff)

        for z in 0..<level.depth {
            for x in 0..<level.width {
                let point = Point(x, z)
                guard let tile = level.tile(at: point), tile != "~" else { continue }
                let centre = SIMD3(worldX(x), 0, worldZ(z))
                if level.path.contains(point) {
                    // A shallow sand bed softens the seams beneath the worn edges.
                    addBox(color: 0xC9A377, size: SIMD3(1, 0.07, 1), at: centre + SIMD3(0, -0.087, 0))
                    addTile("path-tile", centre: centre, size: SIMD3(0.996, 0.46, 0.996), top: -0.006,
                            quarterTurns: (x + 3 * z) % 4)
                } else {
                    addGrass(at: point, centre: centre)
                }
                if tile == "#" {
                    // A raised tile: a smaller grass block standing on the grass.
                    addTile("grass-tile-retry", centre: centre, size: SIMD3(0.895, 0.39, 0.895), top: 0.41,
                            quarterTurns: (x + z) % 4)
                }
            }
        }
    }

    private func addGrass(at point: Point, centre: SIMD3<Float>) {
        let (x, z) = (point.x, point.z)
        // A turf underlay, inset at the board's edge.
        let inset: Float = 0.05
        let left: Float = x == 0 ? inset : 0, right: Float = x == level.width - 1 ? inset : 0
        let back: Float = z == 0 ? inset : 0, front: Float = z == level.depth - 1 ? inset : 0
        addBox(color: 0x88853A, size: SIMD3(1 - left - right, 0.055, 1 - back - front),
               at: centre + SIMD3((left - right) / 2, -0.0405, (back - front) / 2))
        // Irregular turf edges spread a little where grass meets grass, so neighbours close up.
        func grass(_ px: Int, _ pz: Int) -> Bool {
            let p = Point(px, pz)
            return level.tile(at: p).map { $0 != "~" } == true && !level.path.contains(p)
        }
        let spread: Float = 0.032
        let extraL = grass(x - 1, z) ? spread : 0, extraR = grass(x + 1, z) ? spread : 0
        let extraB = grass(x, z - 1) ? spread : 0, extraF = grass(x, z + 1) ? spread : 0
        let tint = BoardScene.grassTints.indices.contains(z) && BoardScene.grassTints[z].indices.contains(x)
            ? UIColor(hex: BoardScene.grassTints[z][x]) : nil
        addTile("grass-tile-retry",
                centre: centre + SIMD3((extraR - extraL) / 2, 0, (extraF - extraB) / 2),
                size: SIMD3(1 + extraL + extraR, 0.47, 1 + extraB + extraF), top: 0.027,
                quarterTurns: (3 * x + z) % 4, tint: tint)
    }

    /// The other levels until their scenery is built: a grass or path slab per tile at its height.
    private func buildPlainTiles() {
        for z in 0..<level.depth {
            for x in 0..<level.width {
                let point = Point(x, z)
                guard let tile = level.tile(at: point), tile != "~" else { continue }
                let top = Float(level.height(at: point))
                addTile(level.path.contains(point) ? "path-tile" : "grass-tile-retry",
                        centre: SIMD3(worldX(x), 0, worldZ(z)), size: SIMD3(0.997, 0.17, 0.997), top: top - 0.006,
                        quarterTurns: (3 * x + z) % 4)
            }
        }
    }

    /// Places a tile model stretched to `size` (world x, height, world z), its top at `top`, turned
    /// by quarter turns about its centre.
    private func addTile(_ name: String, centre: SIMD3<Float>, size: SIMD3<Float>, top: Float,
                         quarterTurns: Int, tint: UIColor? = nil) {
        let model = tint.map { models.node(name, tint: $0) } ?? models.node(name)
        let (low, high) = models.bounds(name)
        let extent = high - low
        let turned = quarterTurns % 2 == 1
        // In the model's own frame, x and z swap when it is turned a quarter.
        let local = SIMD3(turned ? size.z : size.x, size.y, turned ? size.x : size.z)
        model.simdScale = local / extent
        let fit = SCNNode()
        fit.simdPosition = SIMD3(centre.x, top - size.y, centre.z)
        fit.simdEulerAngles = SIMD3(0, Float(quarterTurns) * .pi / 2, 0)
        fit.addChildNode(model)
        scene.rootNode.addChildNode(fit)
    }

    // MARK: - Pieces

    private func addSocket() {
        let socket = models.node("socket-tile-fit")
        socket.simdPosition = position(of: level.socket) + SIMD3(0, -0.256, 0)
        scene.rootNode.addChildNode(socket)
    }

    private func addBattery() {
        battery.addChildNode(models.node("battery-cell-fit"))
        scene.rootNode.addChildNode(battery)
    }

    private func addCourier() {
        let skin = models.node("coral-courier")
        // The artwork faces +z; the courier walks toward its local -z.
        skin.simdEulerAngles = SIMD3(0, .pi, 0)
        courier.addChildNode(skin)
        // A small marker in front of the feet shows which way the courier faces.
        let cone = SCNCone(topRadius: 0, bottomRadius: 0.13, height: 0.21)
        cone.radialSegmentCount = 3
        cone.firstMaterial = material(0x4B6650)
        let pointer = SCNNode(geometry: cone)
        pointer.simdPosition = SIMD3(0, 0.024, -0.39)
        pointer.simdEulerAngles = SIMD3(-.pi / 2, 0, 0)
        pointer.simdScale = SIMD3(1.15, 1, 1)
        courier.addChildNode(pointer)
        scene.rootNode.addChildNode(courier)
        shadow.geometry?.firstMaterial = material(0x90704D)
        scene.rootNode.addChildNode(shadow)
    }

    private func addBox(color: UInt32, size: SIMD3<Float>, at centre: SIMD3<Float>) {
        let box = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: 0)
        box.firstMaterial = material(color)
        let node = SCNNode(geometry: box)
        node.simdPosition = centre
        scene.rootNode.addChildNode(node)
    }

    private func material(_ color: UInt32) -> SCNMaterial {
        let key = String(color, radix: 16)
        if let material = materials[key] { return material }
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(hex: color)
        material.roughness.contents = 0.87
        material.metalness.contents = 0
        materials[key] = material
        return material
    }

    // MARK: - Showing a state

    /// Places everything for a step from `from` to `to`, `progress` of the way through (0 to 1).
    func show(from: SimState, to: SimState, progress: Double) {
        let u = Float(min(max(progress, 0), 1))
        let e = u * u * (3 - 2 * u)
        let start = position(of: from.position), end = position(of: to.position)
        let moving = from.position != to.position
        var place = start + (end - start) * e
        let ground = place.y
        if moving { place.y += sin(.pi * e) * 0.12 }
        courier.simdPosition = place
        let angle = -Float(from.heading) * .pi / 2 + (-Float(to.heading) + Float(from.heading)) * .pi / 2 * e
        courier.simdEulerAngles = SIMD3(0, angle, 0)
        shadow.simdPosition = SIMD3(place.x, ground + 0.006, place.z)

        // The cell rides on the courier's pack while carried; mid-step it follows the state the
        // step started from, and settles into the new state when the step ends.
        let load = u >= 1 ? to.load : from.load
        switch load {
        case .carried:
            let pack: Float = 0.29
            battery.simdScale = SIMD3(repeating: 0.8)
            battery.simdPosition = place + SIMD3(sin(angle) * pack, 0.49, cos(angle) * pack)
        case .waiting:
            battery.simdScale = SIMD3(repeating: 1)
            battery.simdPosition = position(of: level.cell)
        case .delivered:
            battery.simdScale = SIMD3(repeating: 1)
            battery.simdPosition = position(of: level.socket) + SIMD3(0, 0.04, 0)
        }
    }
}

// MARK: - Colours

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    func mix(_ other: UIColor, _ amount: CGFloat) -> UIColor {
        var (r1, g1, b1, a1) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        var (r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: a1 + (a2 - a1) * amount)
    }
}
