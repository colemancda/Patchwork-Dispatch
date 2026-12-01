"""Converts the courier's rigged walking model from Meshy (a GLB with a skeleton and one walk cycle)
into a Y-up USDZ with the skeleton and animation, at the courier's game height with its feet's
centre on the origin, like coral-courier.usdz.

Run with Blender's own Python:

    /Applications/Blender.app/Contents/MacOS/Blender -b -P Tools/convert_walker.py -- \
        --source path/to/Animation_Walking_withSkin.glb \
        [--out PatchworkDispatch.swiftpm/Sources/AppModule/Resources/Models/coral-courier-walk.usdz]

The source is the "walking_glb_url" of Meshy rigging task 01a2321b-d06e-7163-867e-1b9aec99fb5d,
made from the courier's image-to-3d task b8182362-79be-5a47-942e-27081cd3a2f1.
"""

import argparse
import json
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
HEIGHT = 0.88  # The courier's height in metres, as in models.json.
TEXTURE = 1024


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--out", type=Path,
                        default=HERE.parent / "PatchworkDispatch.swiftpm/Sources/AppModule/Resources/Models/coral-courier-walk.usdz")
    return parser.parse_args(argv)


def mesh_bounds(meshes):
    """The box around the meshes as posed on the first frame, in world space (Blender is Z-up)."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    points = []
    for o in meshes:
        evaluated = o.evaluated_get(depsgraph)
        points += [evaluated.matrix_world @ v.co for v in evaluated.to_mesh().vertices]
        evaluated.to_mesh_clear()
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return low, high


def main():
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(args.source))
    scene = bpy.context.scene
    # Blender's glTF importer adds an icosphere to draw bones with; keep only the skinned mesh.
    for o in [o for o in scene.objects if o.type == "MESH" and not any(m.type == "ARMATURE" for m in o.modifiers)]:
        bpy.data.objects.remove(o, do_unlink=True)
    meshes = [o for o in scene.objects if o.type == "MESH"]
    armatures = [o for o in scene.objects if o.type == "ARMATURE"]
    if len(meshes) != 1 or len(armatures) != 1:
        raise RuntimeError(f"expected one mesh and one armature, found {len(meshes)} and {len(armatures)}")
    action = armatures[0].animation_data.action
    start, end = (int(round(f)) for f in action.frame_range)
    scene.frame_start, scene.frame_end = start, end
    scene.frame_set(start)

    # Scale the whole hierarchy about the origin to the courier's height, and put the centre of
    # its feet on the origin. The transform goes on the topmost object; baking it in would detach
    # the animation from the skeleton.
    low, high = mesh_bounds(meshes)
    scale = HEIGHT / (high.z - low.z)
    centre = (low + high) / 2
    placement = Matrix.Translation(Vector((-centre.x, -centre.y, -low.z)) * scale) @ Matrix.Scale(scale, 4)
    for top in [o for o in scene.objects if o.parent is None]:
        top.matrix_world = placement @ top.matrix_world
    bpy.context.view_layer.update()

    # Report how far the hips travel, so the game can tell whether the walk moves on the spot.
    hips = armatures[0].pose.bones.get("Hips")
    travel = []
    for frame in (start, end):
        scene.frame_set(frame)
        travel.append(list((armatures[0].matrix_world @ hips.head) if hips else Vector()))
    scene.frame_set(start)

    args.out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.usd_export(
        filepath=str(args.out),
        selected_objects_only=False,
        export_animation=True,
        export_armatures=True,
        export_shapekeys=False,
        only_deform_bones=True,
        export_lights=False,
        export_cameras=False,
        export_materials=True,
        generate_preview_surface=True,
        convert_world_material=False,
        export_textures_mode="NEW",
        usdz_downscale_size=str(TEXTURE),
        convert_orientation=True,
        export_global_up_selection="Y",
        export_global_forward_selection="NEGATIVE_Z",
    )
    low, high = mesh_bounds(meshes)
    report = {
        "frames": [start, end],
        "fps": scene.render.fps,
        "scale": round(scale, 6),
        "zup_min": [round(v, 4) for v in low],
        "zup_max": [round(v, 4) for v in high],
        "hips_start_end": [[round(v, 4) for v in p] for p in travel],
        "bytes": args.out.stat().st_size,
    }
    print("CONVERTED " + json.dumps(report), flush=True)


main()
