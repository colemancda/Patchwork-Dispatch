// Loads every .usdz in a folder with SceneKit and prints what the game will get: bounding box in
// SceneKit's Y-up coordinates, vertex count, and which material maps arrived.
//
//     swift Tools/check_models.swift [folder]
//
// The folder defaults to the app's Resources/Models. Exits with 1 if a file fails to load or
// arrives without a physically based, textured material.
import Foundation
import SceneKit

let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first
    ?? "PatchworkDispatch.swiftpm/Sources/AppModule/Resources/Models")
let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "usdz" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }

func f<T: BinaryFloatingPoint>(_ v: T) -> String { String(format: "%7.3f", Double(v)) }
var failed = false
for url in files {
    let name = url.deletingPathExtension().lastPathComponent
    do {
        let scene = try SCNScene(url: url, options: [.checkConsistency: true])
        let (low, high) = scene.rootNode.boundingBox
        var vertices = 0, geometries = 0, maps = Set<String>(), problems: [String] = []
        scene.rootNode.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            geometries += 1
            vertices += geometry.sources(for: .vertex).first?.vectorCount ?? 0
            for material in geometry.materials {
                if material.lightingModel != .physicallyBased { problems.append("not physically based") }
                for (label, property) in [("base", material.diffuse), ("normal", material.normal),
                                          ("rough", material.roughness), ("metal", material.metalness),
                                          ("emit", material.emission)]
                where property.contents != nil && !(property.contents is PlatformColor)
                    && !(property.contents is NSNumber) {
                    maps.insert(label)
                }
            }
        }
        if !maps.contains("base") { problems.append("no base colour texture") }
        if geometries == 0 { problems.append("no geometry") }
        failed = failed || !problems.isEmpty
        print("\(name.padding(toLength: 26, withPad: " ", startingAt: 0)) min(\(f(low.x)) \(f(low.y)) \(f(low.z)))  max(\(f(high.x)) \(f(high.y)) \(f(high.z)))  verts \(vertices)  maps \(maps.sorted().joined(separator: ","))\(problems.isEmpty ? "" : "  PROBLEM: " + problems.joined(separator: "; "))")
    } catch {
        failed = true
        print("\(name): failed to load: \(error)")
    }
}
exit(failed ? 1 : 0)

#if os(macOS)
typealias PlatformColor = NSColor
#else
typealias PlatformColor = UIColor
#endif
