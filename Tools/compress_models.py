"""Shrinks Patchwork Dispatch's USDZ models by re-encoding their PNG textures as JPEG.

A USDZ is a zip that stores its files uncompressed, so whatever a texture weighs it weighs in the
app. Meshy's base colour maps arrive as JPEG already, but the normal and metal-roughness maps come
as lossless PNG and make up about half the app. This reopens each model, saves every PNG texture
as a JPEG (no alpha is used by any of them), points the material at the new file and repacks the
USDZ. convert_models.py runs it on every model it exports; run it alone on models already
converted with Blender 4.2 or later (it uses Blender's bundled USD library) on a Mac
(it encodes with sips):

    /Applications/Blender.app/Contents/MacOS/Blender -b -P Tools/compress_models.py -- \
        [--quality 90] [path/to/model.usdz ...]

With no paths it compresses every model in the app's Resources/Models folder. A model with no PNG
texture left is skipped, so running it twice changes nothing.
"""

import argparse
import pathlib
import shutil
import subprocess
import sys
import tempfile
import zipfile

from pxr import Sdf, Usd, UsdShade, UsdUtils

HERE = pathlib.Path(__file__).resolve().parent
MODELS = HERE.parent / "PatchworkDispatch.swiftpm" / "Sources" / "AppModule" / "Resources" / "Models"
DEFAULT_QUALITY = 90


def compress(usdz, quality=DEFAULT_QUALITY):
    """Re-encodes `usdz`'s PNG textures as JPEG in place. Returns (bytes before, bytes after)."""
    usdz = pathlib.Path(usdz)
    before = usdz.stat().st_size
    with tempfile.TemporaryDirectory() as temp:
        temp = pathlib.Path(temp)
        with zipfile.ZipFile(usdz) as archive:
            archive.extractall(temp)
            layer = next(n for n in archive.namelist() if n.endswith((".usdc", ".usda", ".usd")))
        stage = Usd.Stage.Open(str(temp / layer))
        changed = False
        for prim in stage.Traverse():
            shader = UsdShade.Shader(prim)
            if not shader or shader.GetIdAttr().Get() != "UsdUVTexture":
                continue
            file_input = shader.GetInput("file")
            path = file_input.Get().path if file_input and file_input.Get() else ""
            if not path.lower().endswith(".png"):
                continue
            source = (temp / layer).parent / path
            target = source.with_suffix(".jpg")
            # sips keeps the stored values: these PNGs carry no colour profile to convert from.
            # (Blender's own JPEG writer ignores the quality asked for.)
            subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", str(quality),
                            str(source), "--out", str(target)], check=True, capture_output=True)
            source.unlink()
            # Keep the path anchored ("./textures/..."), or the packager files it elsewhere.
            file_input.Set(Sdf.AssetPath(path[: -len(".png")] + ".jpg"))
            changed = True
        if not changed:
            return before, before
        stage.GetRootLayer().Save()
        packed = temp / "packed.usdz"
        if not UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(str(temp / layer)), str(packed)):
            raise RuntimeError(f"{usdz.name}: could not repack")
        shutil.copyfile(packed, usdz)
    return before, usdz.stat().st_size


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="compress_models.py")
    parser.add_argument("--quality", type=int, default=DEFAULT_QUALITY)
    parser.add_argument("paths", nargs="*", type=pathlib.Path)
    args = parser.parse_args(argv)
    paths = args.paths or sorted(MODELS.glob("*.usdz"))
    total_before = total_after = 0
    for path in paths:
        before, after = compress(path, args.quality)
        total_before += before
        total_after += after
        print(f"COMPRESSED {path.name}: {before / 1e6:.1f} -> {after / 1e6:.1f} MB", flush=True)
    print(f"DONE {total_before / 1e6:.1f} -> {total_after / 1e6:.1f} MB", flush=True)


if __name__ == "__main__":
    main()
