"""Fits a Meshy floating-island cliff to a square board, the way the web build's "-fit" cliffs are:
the flat top plateau turned square to the axes, centred on the origin, stretched to span the board
(one metre a tile) a hair inside its edges, with its top just below y = 0, where the game lays its
tiles. It is fitted twice: first by the plateau, then by the walls just below it, which is where
the tiles' edges show. --depth squashes or stretches it to a height.

Run with Blender 4.2 or later:

    /Applications/Blender.app/Contents/MacOS/Blender -b -P Tools/fit_cliff.py -- \
        --source raw.glb --out <dir>/meadow-cliff-10.glb --tiles 10 --depth 9 --faces 90000

Then convert the fitted GLB as any other model (Tools/models.json, origin "authored"):

    Blender -b -P Tools/convert_models.py -- --source <dir> --only meadow-cliff-10

The plateau is found as the vertices within --band (a fraction of the island's height) of its
highest point. Prints the turn, the scales and the plateau it found.
"""

import argparse
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="fit_cliff.py")
    parser.add_argument("--source", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--tiles", type=float, required=True)
    # The canal cliff's plateau spans 0.991 of its board and its top is 0.097 below the tiles.
    parser.add_argument("--fill", type=float, default=0.991)
    parser.add_argument("--top", type=float, default=-0.097)
    parser.add_argument("--band", type=float, default=0.03, help="plateau band, as a fraction of the height")
    parser.add_argument("--depth", type=float, default=None,
                        help="the island's height from its top to its lowest point, in metres; by default it keeps its proportions")
    parser.add_argument("--faces", type=int, default=None, help="decimate to about this many triangles")
    parser.add_argument("--wall", type=float, default=0.995,
                        help="where the walls just below the top should stand, as a fraction of the board's half width")
    return parser.parse_args(argv)


def vertices(meshes):
    """Every vertex in world space (Blender's Z-up), as an n×3 array."""
    chunks = []
    for o in meshes:
        n = len(o.data.vertices)
        local = np.empty(n * 3, dtype=np.float64)
        o.data.vertices.foreach_get("co", local)
        local = local.reshape(n, 3)
        m = np.array(o.matrix_world)
        chunks.append(local @ m[:3, :3].T + m[:3, 3])
    return np.concatenate(chunks)


def main():
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=args.source)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    points = vertices(meshes)
    height = points[:, 2].max() - points[:, 2].min()
    plateau = points[points[:, 2] > points[:, 2].max() - args.band * height][:, :2]

    # The turn about the vertical that squares the plateau's footprint with the axes.
    best = None
    for tenth in range(0, 900):
        angle = math.radians(tenth / 10)
        c, s = math.cos(angle), math.sin(angle)
        u = plateau[:, 0] * c + plateau[:, 1] * s
        v = -plateau[:, 0] * s + plateau[:, 1] * c
        area = np.ptp(u) * np.ptp(v)
        if best is None or area < best[0]:
            best = (area, angle, (u.min() + u.max()) / 2, (v.min() + v.max()) / 2, np.ptp(u), np.ptp(v))
    _, angle, cu, cv, width, length = best
    # Width and length are fitted apart, so the plateau comes out square.
    scale_x = args.tiles * args.fill / width
    scale_y = args.tiles * args.fill / length
    scale_z = args.depth / height if args.depth else (scale_x + scale_y) / 2
    top = points[:, 2].max()

    # Turn by -angle so the plateau's edges lie along x and y, centre it, scale it and drop its top
    # to --top (Blender z is the game's y).
    turn = Matrix.Rotation(-angle, 4, "Z")
    scale = Matrix.Diagonal((scale_x, scale_y, scale_z, 1))
    placement = (Matrix.Translation((0, 0, args.top)) @ scale
                 @ Matrix.Translation((-cu, -cv, -top)) @ turn)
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

    # The plateau's edge can be ragged (grass fringe, a rock on top), so fit again by the walls: the
    # rock 0.1 to 0.5 m below the top, near the middle of each side, where the tiles' edges must meet.
    fitted = vertices(meshes)
    below = fitted[(fitted[:, 2] < args.top - 0.1) & (fitted[:, 2] > args.top - 0.5)]
    middle = args.tiles * 0.3
    walls = {}
    for axis, other in ((0, 1), (1, 0)):
        near = below[np.abs(below[:, other]) < middle][:, axis]
        walls[axis] = (np.percentile(-near, 90), np.percentile(near, 90))  # (low side, high side) distances
    half = args.tiles / 2 * args.wall
    sx = 2 * half / (walls[0][0] + walls[0][1])
    sy = 2 * half / (walls[1][0] + walls[1][1])
    cx = (walls[0][1] - walls[0][0]) / 2
    cy = (walls[1][1] - walls[1][0]) / 2
    correction = (Matrix.Translation((0, 0, args.top)) @ Matrix.Diagonal((sx, sy, 1, 1))
                  @ Matrix.Translation((-cx, -cy, -args.top)))
    print(f"WALLS x -{walls[0][0]:.3f} +{walls[0][1]:.3f} y -{walls[1][0]:.3f} +{walls[1][1]:.3f} "
          f"-> scale {sx:.4f} {sy:.4f}", flush=True)
    for o in meshes:
        o.matrix_world = correction @ o.matrix_world
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    before = sum(len(o.data.polygons) for o in meshes)
    if args.faces and before > args.faces:
        for o in meshes:
            modifier = o.modifiers.new("decimate", "DECIMATE")
            modifier.ratio = args.faces / before
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=modifier.name)
    after = sum(len(o.data.polygons) for o in meshes)
    print(f"FACES {before} -> {after}", flush=True)

    fitted = vertices(meshes)
    print(f"FIT turn {math.degrees(angle):.1f}° scale {scale_x:.4f} {scale_y:.4f} {scale_z:.4f} "
          f"plateau {width:.3f}×{length:.3f} before "
          f"bounds x {fitted[:, 0].min():.2f}…{fitted[:, 0].max():.2f} y {fitted[:, 1].min():.2f}…{fitted[:, 1].max():.2f} "
          f"z {fitted[:, 2].min():.2f}…{fitted[:, 2].max():.2f}", flush=True)
    bpy.ops.export_scene.gltf(filepath=args.out, export_format="GLB", use_selection=False)


if __name__ == "__main__":
    main()
