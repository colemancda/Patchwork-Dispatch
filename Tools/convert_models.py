"""Converts Patchwork Dispatch's Meshy GLB models to USDZ for SceneKit.

SceneKit cannot read glTF, so each model in Tools/models.json is imported into Blender, given the
scale and origin the web game gives it at load time (core/assets.js normalizeModel), and exported
as a Y-up USDZ with a UsdPreviewSurface material (base colour, normal, roughness, metalness), its
PNG textures re-encoded as JPEG by compress_models.py. The Swift game then loads each file and
places it without measuring it first.

Run with Blender 4.2 or later (tested with 5.3):

    /Applications/Blender.app/Contents/MacOS/Blender -b -P Tools/convert_models.py -- \
        --source <web project>/public/models [--out <dir>] [--only path-tile ...]

--source  folder holding the .glb files named in models.json
--out     where the .usdz files go (default: the app's Resources/Models folder)
--only    convert just these models

Each converted model prints one line with its scale and its bounding box in the exported file's
Y-up coordinates; Tools/check_models.swift loads the files in SceneKit and compares against them.
"""

import argparse
import json
import pathlib
import sys

import bpy
from mathutils import Matrix, Vector

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import compress_models  # noqa: E402
REPO = HERE.parent
DEFAULT_OUT = REPO / "PatchworkDispatch.swiftpm" / "Sources" / "AppModule" / "Resources" / "Models"


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="convert_models.py")
    parser.add_argument("--source", required=True, type=pathlib.Path)
    parser.add_argument("--out", type=pathlib.Path, default=DEFAULT_OUT)
    parser.add_argument("--only", nargs="*", default=None)
    return parser.parse_args(argv)


def world_bounds(objects):
    """The box around every mesh's local bounding box corners in world space, the way three.js's
    Box3.setFromObject measures (exact here, since every node transform is axis aligned)."""
    points = [o.matrix_world @ Vector(corner) for o in objects for corner in o.bound_box]
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return low, high


def convert(entry, source, out):
    name = entry["name"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source / f"{name}.glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"{name}: no meshes")

    # Blender is Z-up: glTF (x, y, z) arrives as (x, -z, y). Width is x, height Blender z,
    # length Blender y.
    low, high = world_bounds(meshes)
    extent = high - low
    measured = {"width": extent.x, "height": extent.z, "length": extent.y}[entry["measure"]]
    scale = entry["size"] / measured

    # Scale about the file's origin, then, for "base", put the bottom centre on the origin.
    offset = Vector((0.0, 0.0, 0.0))
    if entry["origin"] == "base":
        centre = (low + high) / 2
        offset = Vector((-centre.x * scale, -centre.y * scale, -low.z * scale))
    elif entry["origin"] != "authored":
        raise ValueError(f"{name}: unknown origin {entry['origin']!r}")
    placement = Matrix.Translation(offset) @ Matrix.Scale(scale, 4)

    # Bake every node transform into the vertices: one mesh per file, identity transform.
    for o in meshes:
        world = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = placement @ world
    for o in [o for o in bpy.context.scene.objects if o.type != "MESH"]:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) == 1:
        meshes[0].name = name.replace("-", "_")

    low, high = world_bounds(meshes)
    out.mkdir(parents=True, exist_ok=True)
    target = out / f"{name}.usdz"
    bpy.ops.wm.usd_export(
        filepath=str(target),
        selected_objects_only=False,
        export_animation=False,
        export_lights=False,
        export_cameras=False,
        export_materials=True,
        generate_preview_surface=True,
        convert_world_material=False,
        export_textures_mode="NEW",
        usdz_downscale_size=str(entry["texture"]),
        convert_orientation=True,
        export_global_up_selection="Y",
        export_global_forward_selection="NEGATIVE_Z",
    )
    # The normal and roughness maps come out as PNG, which the uncompressed USDZ keeps at full size.
    compress_models.compress(target)
    # The same box in the exported Y-up axes: (x, y, z) = (x, z, -y).
    y_up_low = (low.x, low.z, -high.y)
    y_up_high = (high.x, high.z, -low.y)
    report = {
        "name": name,
        "scale": round(scale, 6),
        "min": [round(v, 4) for v in y_up_low],
        "max": [round(v, 4) for v in y_up_high],
        "bytes": target.stat().st_size,
    }
    print("CONVERTED " + json.dumps(report), flush=True)
    return report


def main():
    args = parse_args()
    manifest = json.loads((HERE / "models.json").read_text())
    entries = [e for e in manifest["models"] if args.only is None or e["name"] in args.only]
    if args.only:
        unknown = set(args.only) - {e["name"] for e in entries}
        if unknown:
            sys.exit(f"Not in models.json: {', '.join(sorted(unknown))}")
    reports = [convert(entry, args.source.resolve(), args.out.resolve()) for entry in entries]
    total = sum(r["bytes"] for r in reports)
    print(f"DONE {len(reports)} models, {total / 1e6:.1f} MB in {args.out}", flush=True)


if __name__ == "__main__":
    main()
