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

    let models = ModelLibrary.shared
    private let courier = SCNNode()
    /// The courier's walk cycle, played while it steps or turns.
    private var walk: SCNAnimationPlayer?
    private var isWalking = false
    /// Seconds since the scene started, and when the courier last moved, so the walk does not stop
    /// and restart in the moment between two steps of a run.
    private var clock: Double = 0
    private var lastMoved: Double = -1
    private let shadow: SCNNode
    private let battery = SCNNode()
    private var materials: [String: SCNMaterial] = [:]
    /// Scenery that follows a step, such as the drawbridge or the crates: called with the states a
    /// step goes from and to, and how far through it is, eased (0 to 1).
    var followers: [(SimState, SimState, Float) -> Void] = []
    /// Scenery that moves on its own, such as the windmill's sails: called with each frame's seconds.
    var spinners: [(Float) -> Void] = []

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
        case .garden: buildGarden()
        case .canal: buildCanal()
        case .meadow: buildMeadow()
        case .terraces: buildTerraces()
        case .crates: buildCrates()
        case .cascade: buildCascade()
        case .mill: buildMill()
        case .maze: buildMaze()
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

    var isLarge: Bool { level.width > 5 }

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

    /// How far the player has zoomed in: 1 is the fitted view.
    private(set) var zoom: Double = 1
    /// How far the player has turned the board, in radians about its upright axis.
    private(set) var turn: Float = 0
    static let zoomRange = 0.7...2.5
    private var lastFrame: (viewSize: CGSize, board: CGRect, uprightPhone: Bool)?

    /// Where an eased turn or zoom is heading, while one is under way.
    private var goal: (zoom: Double, turn: Float)?

    /// Eases the view to `zoom` and `turn` over the next few frames.
    func ease(zoom: Double, turn: Float) {
        goal = (zoom, turn)
    }

    /// Settles a turn the player let go of on the nearest quarter turn, which keeps the view isometric.
    /// A twist of 15° or more turns at least one quarter that way, so a short twist still counts.
    func settleTurn(from start: Float, by twist: Float) {
        let quarter = Float.pi / 2
        var steps = (twist / quarter).rounded()
        if steps == 0 && abs(twist) >= .pi / 12 { steps = twist > 0 ? 1 : -1 }
        ease(zoom: zoom, turn: ((start / quarter).rounded() + steps) * quarter)
    }

    /// Stops an eased turn or zoom where it is, when the player takes hold again.
    func holdView() {
        goal = nil
    }

    /// Zooms and turns the view, keeping the board's centre where it is.
    func look(zoom: Double, turn: Float) {
        self.zoom = min(max(zoom, BoardScene.zoomRange.lowerBound), BoardScene.zoomRange.upperBound)
        self.turn = turn
        if let last = lastFrame { frame(viewSize: last.viewSize, board: last.board, uprightPhone: last.uprightPhone) }
    }

    /// Fits the board into `board`, a rectangle within a view of `viewSize` points: the board's span
    /// fills the rectangle's shorter side and sits at its centre, though the view draws around it.
    /// On a phone held upright the larger boards are framed tighter, as in the web build.
    func frame(viewSize: CGSize, board: CGRect, uprightPhone: Bool = false) {
        guard viewSize.width > 0, viewSize.height > 0, board.width > 0, board.height > 0 else { return }
        lastFrame = (viewSize, board, uprightPhone)
        let tight = isLarge && uprightPhone
        // Boards wider than 8 tiles widen the 8×8 framing to match.
        let grow = max(1, Float(level.width) / 8)
        let span = isLarge ? CGFloat((tight ? 10.2 : 13.4) * grow) : 8.7
        let pointsPerMetre = max(1, min(board.width / span, board.height / span)) * zoom
        let metresPerPoint = Float(1 / pointsPerMetre)
        cameraNode.camera?.orthographicScale = Double(viewSize.height) / pointsPerMetre / 2
        // Aim from the home corner, then carry the camera round the board's upright axis as the
        // player turns it. The world's up is given explicitly: by default SceneKit aims with the
        // camera's own up, so a camera turned once would keep any tilt from then on.
        cameraNode.simdPosition = SIMD3(8, 6.4, 8)
        cameraNode.simdLook(at: SIMD3(0, isLarge ? (tight ? -0.7 : -2.6) : -1.6, 0),
                            up: SIMD3(0, 1, 0), localFront: SCNNode.simdLocalFront)
        let spin = simd_quatf(angle: turn, axis: SIMD3(0, 1, 0))
        cameraNode.simdPosition = spin.act(cameraNode.simdPosition)
        cameraNode.simdOrientation = spin * cameraNode.simdOrientation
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
        addModel("garden-cliff-flush-fit", at: SIMD3(0, -0.14, 0))
        buildMeadowGround()
        addGardenWaterfall()
    }

    /// Garden Workshop's, Windmill Steps' and Hedge Maze's ground: turf and path tiles at one height.
    /// A `#` tile is a raised grass block in the garden and a hedge elsewhere.
    func buildMeadowGround() {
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
                if tile == "#" && level.id != .garden {
                    addModel("meadow-hedge-fit", at: centre)
                } else if tile == "#" {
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

    /// The thin grass or path tile the canal, terrace and quay levels lay on their rock, its top at `top`.
    func addSurfaceTile(at point: Point, top: Float) {
        addTile(level.path.contains(point) ? "path-tile" : "grass-tile-retry",
                centre: SIMD3(worldX(point.x), 0, worldZ(point.z)), size: SIMD3(0.997, 0.17, 0.997),
                top: top - 0.006, quarterTurns: (3 * point.x + point.z) % 4)
    }

    /// Places a model by its own origin.
    @discardableResult
    func addModel(_ name: String, at position: SIMD3<Float>, in parent: SCNNode? = nil) -> SCNNode {
        let node = models.node(name)
        node.simdPosition = position
        (parent ?? scene.rootNode).addChildNode(node)
        return node
    }

    /// Places a tile model stretched to `size` (world x, height, world z), its top at `top`, turned
    /// by quarter turns about its centre.
    func addTile(_ name: String, centre: SIMD3<Float>, size: SIMD3<Float>, top: Float,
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
        // The rigged courier from Meshy, with its walk cycle (Tools/convert_walker.py).
        let skin = models.animatedNode("coral-courier-walk")
        skin.enumerateHierarchy { node, stop in
            guard let key = node.animationKeys.first, let player = node.animationPlayer(forKey: key) else { return }
            player.animation.repeatCount = .infinity
            player.animation.isRemovedOnCompletion = false
            player.animation.blendInDuration = 0.15
            // Meshy's cycle at its own pace (1.04 s for two strides); faster, the legs outrun the
            // courier's 0.32 s steps, which ease in and out of every tile.
            player.speed = 1.0
            player.stop()
            walk = player
            stop.pointee = true
        }
        // The artwork faces +z; the courier walks toward its local -z.
        skin.simdEulerAngles = SIMD3(0, .pi, 0)
        courier.addChildNode(skin)
        scene.rootNode.addChildNode(courier)
        shadow.geometry?.firstMaterial = material(0x90704D)
        scene.rootNode.addChildNode(shadow)
    }

    @discardableResult
    func addBox(color: UInt32, size: SIMD3<Float>, at centre: SIMD3<Float>, in parent: SCNNode? = nil) -> SCNNode {
        addBox(materials: [material(color)], size: size, at: centre, in: parent)
    }

    /// A box whose faces use `materials` in SceneKit's order: front (+z), right, back, left, top, bottom.
    @discardableResult
    func addBox(materials: [SCNMaterial], size: SIMD3<Float>, at centre: SIMD3<Float>, in parent: SCNNode? = nil) -> SCNNode {
        let box = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: 0)
        box.materials = materials
        let node = SCNNode(geometry: box)
        node.simdPosition = centre
        (parent ?? scene.rootNode).addChildNode(node)
        return node
    }

    func material(_ color: UInt32, roughness: Double = 0.87) -> SCNMaterial {
        cachedMaterial("\(String(color, radix: 16))-\(roughness)") { material in
            material.diffuse.contents = UIColor(hex: color)
            material.roughness.contents = roughness
        }
    }

    /// A material made once per key and shared after that.
    func cachedMaterial(_ key: String, _ make: (SCNMaterial) -> Void) -> SCNMaterial {
        if let material = materials[key] { return material }
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.metalness.contents = 0
        material.roughness.contents = 0.87
        make(material)
        materials[key] = material
        return material
    }

    /// A painted texture repeated `repeats` times across a face, moved along by `shift` repeats.
    func painted(_ image: UIImage, key: String, roughness: Double, repeats: SIMD2<Float> = .one,
                 shift: Float = 0) -> SCNMaterial {
        cachedMaterial("\(key)-\(repeats.x)-\(repeats.y)-\(shift)") { material in
            material.diffuse.contents = image
            material.diffuse.wrapS = .repeat
            material.diffuse.wrapT = .repeat
            material.diffuse.mipFilter = .linear
            material.diffuse.maxAnisotropy = 4
            material.diffuse.contentsTransform = SCNMatrix4Mult(
                SCNMatrix4MakeScale(repeats.x, repeats.y, 1), SCNMatrix4MakeTranslation(shift, 0, 0))
            material.roughness.contents = roughness
        }
    }

    /// The rock for a block `width` wide and `height` tall, its moss lip at the block's top edge.
    func rock(width: Float = 0.973, height: Float, shift: Float = 0) -> SCNMaterial {
        painted(PaintedTextures.wall, key: "rock", roughness: 0.92,
                repeats: SIMD2(width, height / PaintedTextures.wallUnits), shift: shift)
    }

    /// A rock block standing under a tile, its top at `top`, going down to the cliff's support.
    func addWallBlock(at point: Point, top: Float, bottom: Float = -0.68) {
        let height = top - bottom
        let shift = Float((point.x * 37 + point.z * 11) % 10) / 10
        addBox(materials: [rock(height: height, shift: shift)], size: SIMD3(0.973, height, 0.973),
               at: SIMD3(worldX(point.x), (top + bottom) / 2, worldZ(point.z)))
    }

    /// The water that leaves the island through the cliff's carved sluice: it tapers from a full
    /// tile wide to the spout between `start` and the cliff's edge, on a cliff `scale` times the
    /// 5×5 island's size, then falls down the cliff's face.
    func addSpout(from start: Float, scale: Float = 1) {
        let lip: Float = -0.219
        let half: [Float] = [0.4925, 0.4925, 0.10 * scale, 0.10 * scale]
        let zs: [Float] = [start, start + 0.1, 2.18 * scale, 2.5 * scale]
        let ys: [Float] = [lip, lip, lip * (scale + 1) / 2, lip * scale]
        var points: [SCNVector3] = []
        for i in 0..<4 {
            points.append(SCNVector3(-half[i], ys[i], zs[i]))
            points.append(SCNVector3(half[i], ys[i], zs[i]))
        }
        let indices: [Int32] = [0, 2, 1, 1, 2, 3, 2, 4, 3, 3, 4, 5, 4, 6, 5, 5, 6, 7]
        let normals = Array(repeating: SCNVector3(0, 1, 0), count: points.count)
        // The water shader lays its own coordinates; these only give the surface somewhere to put them.
        let uvs = points.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.z)) }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals),
                                             SCNGeometrySource(textureCoordinates: uvs)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        // It quickens as it narrows toward the lip.
        let water = waterMaterial(BoardScene.water, flow: SIMD2(0, 0.42)).copy() as! SCNMaterial
        water.isDoubleSided = true
        geometry.materials = [water]
        scene.rootNode.addChildNode(SCNNode(geometry: geometry))
        addSluiceFall(scale: scale)
    }

    static let water: UInt32 = 0x399EB5

    /// Advances scenery that moves on its own by `seconds`.
    func spin(by seconds: Double) {
        clock += seconds
        // Settle back to standing once the courier has been still for a moment.
        if isWalking && clock - lastMoved > 0.12 {
            walk?.stop(withBlendOutDuration: 0.2)
            isWalking = false
        }
        if let goal {
            let k = min(1, seconds * 12)
            var next = (zoom: zoom + (goal.zoom - zoom) * k, turn: turn + (goal.turn - turn) * Float(k))
            if abs(goal.turn - next.turn) < 0.002 && abs(goal.zoom - next.zoom) < 0.002 {
                next = goal
                self.goal = nil
            }
            look(zoom: next.zoom, turn: next.turn)
        }
        for spinner in spinners { spinner(Float(seconds)) }
    }

    // MARK: - Showing a state

    /// Places everything for a step from `from` to `to`, `progress` of the way through (0 to 1).
    func show(from: SimState, to: SimState, progress: Double) {
        let u = Float(min(max(progress, 0), 1))
        let e = u * u * (3 - 2 * u)
        let start = position(of: from.position), end = position(of: to.position)
        let place = start + (end - start) * e
        let ground = place.y
        for follower in followers { follower(from, to, e) }
        if u < 1 && (from.position != to.position || from.heading != to.heading) {
            lastMoved = clock
            if !isWalking {
                walk?.blendFactor = 1
                walk?.play()
                isWalking = true
            }
        }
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
