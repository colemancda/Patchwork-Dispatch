import SceneKit

/// Loads the bundled USDZ models once and hands out copies. Tools/convert_models.py has already
/// given each model its game scale and origin, so a copy can be placed as it is.
@MainActor
final class ModelLibrary {
    static let shared = ModelLibrary()

    private var prototypes: [String: SCNNode] = [:]

    /// A copy of the model named `name` (its file name without .usdz). Copies share geometry and
    /// materials; use `tinted` for a copy with its own materials.
    func node(_ name: String) -> SCNNode {
        prototype(name).clone()
    }

    /// A copy whose materials are multiplied by `tint`.
    func node(_ name: String, tint: UIColor) -> SCNNode {
        let copy = prototype(name).clone()
        copy.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
            geometry.materials = geometry.materials.map { original in
                let material = original.copy() as! SCNMaterial
                material.multiply.contents = tint
                return material
            }
            node.geometry = geometry
        }
        return copy
    }

    /// A model loaded afresh from its file, for one with a skeleton and animations: a clone would
    /// share its prototype's skeleton.
    func animatedNode(_ name: String) -> SCNNode {
        let holder = SCNNode()
        holder.name = name
        if let url = Bundle.module.url(forResource: name, withExtension: "usdz", subdirectory: "Models"),
           let scene = try? SCNScene(url: url) {
            for child in scene.rootNode.childNodes {
                holder.addChildNode(child)
            }
        } else {
            assertionFailure("Missing model \(name)")
        }
        return holder
    }

    /// The model's bounding box, in its own coordinates.
    func bounds(_ name: String) -> (min: SIMD3<Float>, max: SIMD3<Float>) {
        let (low, high) = prototype(name).boundingBox
        return (SIMD3(Float(low.x), Float(low.y), Float(low.z)), SIMD3(Float(high.x), Float(high.y), Float(high.z)))
    }

    private func prototype(_ name: String) -> SCNNode {
        if let node = prototypes[name] { return node }
        let holder = SCNNode()
        holder.name = name
        if let url = Bundle.module.url(forResource: name, withExtension: "usdz", subdirectory: "Models"),
           let scene = try? SCNScene(url: url) {
            for child in scene.rootNode.childNodes {
                holder.addChildNode(child)
            }
        } else {
            assertionFailure("Missing model \(name)")
        }
        prototypes[name] = holder
        return holder
    }
}
