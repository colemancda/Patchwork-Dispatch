# Patchwork Dispatch on Linux

The plan for running Patchwork Dispatch on Linux (x86_64 and aarch64), and then on Linux handhelds through
PortMaster. Work happens on the `feature/linux` branch. The iOS app must keep building unchanged from
`PatchworkDispatch.swiftpm` throughout.

## The stack

| iOS | Linux |
|---|---|
| SceneKit | [PureSwift/swift-scene](https://github.com/PureSwift/swift-scene): scene graph, glTF/USDZ import, actions, OpenGL 3.3 / GLES 3.0 renderer on SDL3 |
| SwiftUI | [PureSwift/Cacao](https://github.com/PureSwift/Cacao): SwiftUI implementation drawn with Silica (Cairo) and composited through the SDL3 renderer; provides `import SwiftUI` on Linux |
| UIKit drawing (`UIGraphicsImageRenderer`, `UIColor`, `UIBezierPath`) | Silica (CoreGraphics on Cairo), which Cacao already depends on |
| `SCNView` in `UIViewRepresentable` | swift-scene rendering offscreen into Cacao's `ExternalSurfaceView`, input through `.onInput` |
| AVFoundation (`AVAudioEngine`) | SDL3 audio, via `SDL3Mixer` from [PureSwift/SDL](https://github.com/PureSwift/SDL) |
| GameKit | Nothing: achievements are skipped on Linux |
| Settings.bundle credits | An in-game credits sheet |

## The static SDK, and why the game cannot use it

The fully static Swift SDK (musl: `x86_64-swift-linux-musl`, `aarch64-swift-linux-musl`) makes binaries
with no dynamic loader, and `dlopen` does not work in them. A game has to load the machine's GPU driver
(libGL/libEGL/libGLESv2, Mesa or Mali) and SDL has to load X11/Wayland/KMSDRM and ALSA/PulseAudio/PipeWire,
all at run time. Those are glibc libraries matched to the machine, so they cannot be linked in statically
either. A fully static musl build of the game would therefore open no window.

So:

- **The game** is built against glibc with `--static-swift-stdlib`. The Swift runtime, Foundation and every
  Swift package (swift-scene, Cacao, Silica) are linked into the binary. The only dynamic dependencies left are
  glibc, libstdc++, SDL3 (bundled next to the binary, found through an `$ORIGIN` rpath) and the system
  libraries SDL loads. The target is Ubuntu 22.04's glibc 2.35, the oldest that Swift 6.4 supports.
- **The static musl SDK** is used where it does work: `Rules` and `RulesTests`, plus the `Tools/` command
  line tools. CI builds `Rules` with both musl triples to keep the puzzle logic free of platform code.

Both architectures are cross-compiled from macOS with Swift SDKs:

- glibc: `swift-sdk-generator make-linux-sdk --target aarch64-unknown-linux-gnu --distribution-name ubuntu --distribution-version 22.04`, and the same for `x86_64-unknown-linux-gnu`. Add SDL3, Cairo and the other system headers and libraries to the generated sysroot.
- musl: `swift sdk install` of the static SDK matching the toolchain exactly. That needs the swift.org toolchain, not Xcode's.

The Linux CI builds in Docker as a second route: `swift:6.4-jammy`, once per architecture.

## Phase 1: what swift-scene is missing

swift-scene is SceneKit-shaped, but its names differ (`Node`, `Material`, `Geometry`) and the game needs
features it does not have. These go into swift-scene first, upstream, as separate PRs, each with tests and a
`scene-viewer` sample. The game's Linux work starts only once phase 1 is done.

1. **A `SceneKit` compatibility module.** It works the way Cacao provides `SwiftUI`: a module named
   `SceneKit` that maps the SCN API the game uses onto swift-scene. That API is:
   - `SCNScene`, `SCNNode` (`simdPosition`, `simdScale`, `simdOrientation`, `eulerAngles`, `addChildNode`,
     `childNodes`, `renderingOrder`, `animationKeys`, `animationPlayer(forKey:)`)
   - `SCNMaterial`, `SCNGeometry`, `SCNGeometrySource`, `SCNGeometryElement`
   - `SCNBox`, `SCNSphere`, `SCNCylinder`, `SCNLight`, `SCNCamera`
   - `SCNVector3`, `SCNMatrix4`, `SCNAnimationPlayer`

   With this module, `Sources/AppModule/Scene/` compiles on Linux almost unchanged.
2. **Shader modifiers.** The water needs `.geometry` modifiers that scroll texture coordinates with
   `scn_frame.time` and `scn_node.modelTransform`: see `Water.swift` (`waterMaterial`, the falls). The modifier
   should be spliced into the GLSL uber-shader with SceneKit's names (`_geometry`, `scn_frame`, `scn_node`)
   bound to uniforms. `.surface` and `.fragment` can come later; the game does not use them.
3. **Shadows.** The game's directional light casts shadows. This needs a shadow map pass in `OpenGLRenderer`,
   plus `castsShadow`, `shadowMode`, `shadowRadius` and `shadowSampleCount` honoured, at least as PCF.
4. **Particle systems.** `SCNParticleSystem` and `SCNParticlePropertyController` drive the water sparkles
   (`addSparkles`). Only what the game uses is needed: birth rate, life span, size, an image, colour and
   opacity over life, and an emitter box. These are drawn as CPU-updated billboards in one draw call.
5. **Keyframe animation.** `CAKeyframeAnimation` on a node property (in `Water.swift`), and playing,
   blending and stopping the courier's imported skinned walk through `SCNAnimationPlayer`.
6. **Hit testing and projection.** Screen-point `hitTest(_:options:)`, `projectPoint` and `unprojectPoint`.
   These are small, since ray tests and the matrices already exist.
7. **An offscreen renderer.** Today swift-scene's backend owns its own SDL window. Add rendering into a
   framebuffer of a given size and sample count, read back as pixels. See "Cacao integration" below for how
   the frames reach SwiftUI.
8. **`SCNRenderer` and `SCNView`, with a delegate.** `isPlaying`, `antialiasingMode`, `backgroundColor`,
   `pointOfView` and `renderer(_:updateAtTime:)`, so `BoardView.Coordinator` can keep ticking the game once per
   frame (it uses `CADisplayLink` on iOS).
9. **GLES 3.0 profile.** Make sure the uber-shader, shadow pass and particles all run on GLES 3.0 with no
   desktop-only GL, because the handhelds have Mali GPUs with GLES only. Test on Mesa's GLES as well.
10. **USDZ import of the game's models.** Load all 14 models in `Resources/Models` and compare them with
    SceneKit: textures, the `base` and `authored` origins from `Tools/models.json`, and the skinned walker. If
    the USDZ importer falls short, change `Tools/convert_models.py` to also export GLB from the same sources
    (the Meshy GLBs). The Linux build then loads those, which swift-scene's glTF importer supports fully.

Cacao already covers the HUD's SwiftUI. The gaps to check during phase 3 are:
- `RotateGesture`, which is partial;
- `LazyVGrid`;
- `Image` from bundle resources;
- fonts.

Gaps found there go upstream to Cacao the same way.

## Cacao integration: the board in SwiftUI

The game's UI is SwiftUI, and on Linux `import SwiftUI` is Cacao. Cacao draws SwiftUI itself and has no UIKit, so
nothing on Linux can be a `UIViewRepresentable`, a `UIView` or a `UIGestureRecognizer`. The HUD compiles as it is.
`BoardView` is the one view that hosts SceneKit, and it needs a Linux version. The pieces split across three
projects, and none of them depends on another it does not already use:

| Piece | Where | What |
|---|---|---|
| `SDLOffscreenRenderBackend`, `OpenGLFramebuffer` | swift-scene, `SceneSDL` | Draw into a framebuffer of the view's size, multisampled as asked, and read it back |
| `SCNRenderer`, `SCNSceneRenderer`, `SCNSceneRendererDelegate` | swift-scene, `SceneSCN` | SceneKit's frame loop: update, animations, constraints, render, each with its delegate call |
| `SCNView` | swift-scene, `SceneSCN` | SceneKit's view properties on a plain `@MainActor` class rather than a `UIView`. `renderFrame(atTime:)` runs one turn of the loop and returns the frame's pixels |
| `SceneSurface` | the game, `Sources/Linux` | A SwiftUI view that owns an `SCNView` and a Cacao `ExternalSurface`, drives the frames and passes input on |
| `BoardView` | the game, `Sources/Linux` | The Linux board: `SceneSurface` plus the game's camera controls |

swift-scene does not depend on Cacao, and Cacao does not depend on swift-scene. Only the game sees both.
`SceneSurface` is the generic part, so it can move into a small package later if another app wants it.

### Drawing

- `SceneSurface` sizes the `SCNView` from a `GeometryReader` times `displayScale`, so the frame is drawn at the
  window's pixel density.
- Each frame, `SCNView.renderFrame(atTime:)`:
  - calls the delegate's `renderer(_:updateAtTime:)`;
  - moves the scene on when `isPlaying`;
  - draws into its framebuffer with `antialiasingMode`'s samples;
  - reads the pixels back.
- `SceneSurface` publishes them to the `ExternalSurface` as `.rgba` and `isOpaque` (the sky fills the view).
  Rows go `.bottomFirst`, as OpenGL reads them, so the CPU skips a flip.
- `ExternalSurfaceView(surface)` shows the newest frame, composited with the HUD over it.

The scene draws in a second OpenGL context, on a hidden window, on the main thread. Cacao's compositor uses the
SDL renderer, which makes its own context current again before it draws. Check that on both its OpenGL and its
Vulkan renderer. If switching contexts costs too much, draw the scene on its own thread; the surface already
takes frames from any thread.

### The frame loop, in place of `CADisplayLink`

- `SceneSurface` adds a `HostRuntime.addWakeHook` (from the `CacaoHost` product). Cacao runs it once per turn of
  its loop, on the main actor, before it draws its windows.
- While the view is on screen and `isPlaying` is true, the hook draws a frame and publishes it.
- Publishing wakes the loop, and Cacao's presents wait for vsync, so this runs once per display refresh, as a
  display link does. When the game is paused and nothing changes, it stops drawing.
- Leaving the screen (`onDisappear`) stops the hook drawing. Cacao has no way to remove a hook, so it checks a
  flag.
- `BoardView.Coordinator` becomes the `SCNView`'s `SCNSceneRendererDelegate`. Its `renderer(_:updateAtTime:)`
  does what `frame(_:)` does on iOS: `game.tick`, `board.spin` and `board.show`, with the same 0.1 s cap.
- `TimelineView(.animation)` would also tick, and is the portable SwiftUI way to do it. But it rebuilds the view
  each frame, so it is only the fallback.

### Input

`ExternalSurfaceView.onInput` gives the raw input, which is more than SwiftUI gestures give (the mouse wheel,
keys, single fingers). With it the view takes input instead of the gestures around it. The camera controls map
as follows:

| iOS | Linux |
|---|---|
| Pinch | Mouse wheel and trackpad scroll zoom; two fingers on a touch screen pinch, from `.touch` |
| Two-finger twist | Two fingers on a touch screen twist; on a trackpad, a sideways scroll turns |
| One-finger drag turns, and a flick carries on | Primary-button or one-finger drag turns. Speed comes from the last 100 ms of moves, so a flick settles the same way |
| Double tap resets | Double click or double tap: two presses within 0.3 s and 10 points |
| None | Gamepad and keys: left and right turn a quarter, up and down or the shoulders zoom, Back resets |

The two-finger pinch and twist are worked out in `BoardView` from the two touches' distance and angle, the way
`UIPinchGestureRecognizer` and `UIRotationGestureRecognizer` do. The calls into `BoardScene` (`holdView`,
`look`, `settleTurn`, `ease`) stay the same, so `BoardScene` does not change.

### Later: no copy through the CPU

`ExternalSurface(buffers:)` takes dma-bufs. Export the framebuffer's colour as dma-bufs with EGL
(`EGL_MESA_image_dma_buf_export`), and draw into a ring of three. Then publish each buffer's index with a fence
in place of the pixels. That removes `glReadPixels`, and the Mali handhelds need it (see Risks). It needs swift-scene's context to be
EGL, which SDL's is under Wayland and KMSDRM.

### Order

1. swift-scene: the offscreen backend, `SCNRenderer` and `SCNView`, with tests that draw a frame and check its
   pixels and the delegate's order.
2. The game: `SceneSurface`, tried first in a scratch Cacao app with a spinning box. Measure the frame time at
   1080p in the VM.
3. The game: the Linux `BoardView` and its input, in phase 3.
4. The dma-buf path, before PortMaster.

## Phase 2: the Linux package

`PatchworkDispatch.swiftpm/Package.swift` imports `AppleProductTypes`, so `swift build` cannot read it. Add a
second manifest at the repository root, `Package.swift`, for Linux only. It reuses the same sources by path
(SwiftPM only allows paths inside the package root, which is why it sits at the root):

- `Rules` uses `PatchworkDispatch.swiftpm/Sources/Rules`, and `RulesTests` the tests beside it.
- `PatchworkDispatch` is an executable target using `PatchworkDispatch.swiftpm/Sources/AppModule`, with the
  Linux-only files in `Sources/Linux` at the root.
- The dependencies are swift-scene, Cacao and SDL, pinned to revisions.
- The resources are the models, and the sounds converted to Ogg Vorbis (see phase 3).

Then add `Tools/build_linux.sh <arch>`, which builds a release with `--static-swift-stdlib` for one
architecture. It strips the binary, and copies `libSDL3.so.0` and the resource bundle beside it with an
`$ORIGIN` rpath. It packs `patchwork-dispatch-linux-<arch>.tar.gz`, then checks the binary's needed libraries
with `readelf -d` and its glibc floor with `objdump -T | grep GLIBC_`.

## Phase 3: the app's platform seams

Keep the iOS code as it is, and put each seam behind `#if canImport(UIKit)` / `#if os(Linux)`, file by file.

| File | Linux change |
|---|---|
| `PatchworkDispatchApp.swift` | Same `App`/`WindowGroup` under Cacao. Drop `UIApplication` and scene delegate use. |
| `Scene/BoardView.swift` | Behind `#if canImport(UIKit)`. On Linux, `Sources/Linux/BoardView.swift` and `SceneSurface.swift`, as in "Cacao integration". |
| `Scene/PaintedTextures.swift`, `Scene/WaterTextures.swift` | Draw with Silica's `CGContext` instead of `UIGraphicsImageRenderer`. Add a small `PlatformImage`/`PlatformColor` typealias pair for `UIImage`/`UIColor`. |
| `Scene/BoardScene.swift` | `SCNAnimationPlayer` and the display link go through the compatibility module and the frame delegate. |
| `Game/Sounds.swift` | An SDL3Mixer backend: music on a loop, effects on channels, and the same `PDSoundOff` switch. Add a Linux step to `Tools/convert_sounds.sh` that writes `.ogg`. |
| `Game/GameCenter.swift` | A no-op on Linux. |
| `Game/SavedProgress.swift` | `UserDefaults` works on Linux through Foundation. Point it at `$XDG_DATA_HOME/patchwork-dispatch/`, so PortMaster can keep saves in the port folder. |
| `HUD/*` | Should compile under Cacao. Add keyboard and gamepad focus, so the program pad and level grid work without touch: arrows or D-pad move, A places, B removes, Start runs. |
| Settings.bundle | An in-game credits sheet on Linux. |

## Phase 4: desktop Linux

1. Build x86_64 and aarch64 tarballs with `Tools/build_linux.sh`.
2. Run them on:
   - Ubuntu 22.04 and 24.04, and Fedora (x86_64)
   - a Raspberry Pi 5 or an aarch64 VM (aarch64)
   - both Wayland and X11
3. Check that every level plays through: the water, shadows and sparkles look right, the walk animation plays,
   sound plays, and progress persists.
4. Run the existing Rules tests on Linux, with the web parity traces.
5. Add a GitHub Actions workflow:
   - Rules on both musl triples
   - the game on both glibc architectures in `swift:6.4-jammy`
   - the tarballs uploaded as artifacts
6. Later, consider an AppImage or Flatpak.

## Phase 5: PortMaster (only once phase 4 works)

1. **Rendering:** force the GLES 3.0 profile and KMSDRM through SDL. Check frame rate on the low-end target, the
   Mali-G31 (RK3326 / H700), and add a low quality setting there: no shadows, fewer particles, no MSAA,
   half-resolution textures.
2. **SDL3 on the device:** devices ship SDL2. Bundle `libs.aarch64/libSDL3.so.0`, either:
   - a real SDL3 built with KMSDRM and ALSA only, or
   - the sdl3-sdl2-backend shim used by the existing SDL3 ports (taisei, railroadrampage).

   Try the real build first.
3. **Small screens:** layouts for 640×480, 720×720 and 1280×720 with no touch. The HUD must be fully usable
   with the gamepad (from phase 3) and readable at 640×480.
4. **The port folder** `ports/patchworkdispatch/`:
   - `Patchwork Dispatch.sh`, from the standard launcher template: `control.txt`, `GAMEDIR`,
     `LD_LIBRARY_PATH=$GAMEDIR/libs.${DEVICE_ARCH}`, `XDG_DATA_HOME=$GAMEDIR/saves`,
     `$GPTOKEYB "patchworkdispatch" &` for the quit hotkey, and `pm_finish`
   - `patchworkdispatch/` holding the binary, `libs.aarch64/`, the resources, and a `licenses/` folder with
     the game's, SDL's and Swift's (Apache 2.0) licences
   - `port.json`, with `arch: ["aarch64"]`, `rtr: true`, `min_glibc: "2.35"` and genre puzzle
   - `gameinfo.xml`, `README.md`, a 640×480 `screenshot.png` and `cover.png`
5. **Test** on at least one H700 device (muOS or Knulli) and one RK3566 device (ROCKNIX).

   ArkOS, with glibc around 2.30, is out of reach unless the port also bundles its own glibc. Note that in the
   README instead.
6. **Submit:** fork PortMaster-New, run `tools/prepare_repo.sh`, add the port, run
   `tools/build_release.py --do-check`, and open the PR. It would likely be the first Swift port in PortMaster.

## Order and checkpoints

| # | Work | Done when |
|---|---|---|
| 1 | swift-scene PRs 1–10 | `scene-viewer` shows the game's models with shader-modifier water, shadows and sparkles, on desktop GL and GLES 3 |
| 2 | Root `Package.swift` and Rules on Linux | `RulesTests` pass on Linux and both musl triples build `Rules` |
| 3 | Platform seams | The Linux target compiles; the iOS app still builds and runs unchanged |
| 4 | Desktop Linux | Every level is playable on x86_64 and aarch64 from the tarballs; CI is green |
| 5 | PortMaster | Runs at a steady frame rate on an H700 and an RK3566 device; PR opened |

## Risks

- **swift-scene, Cacao and SDL change daily.** Pin revisions in `Package.resolved` and move them on purpose.
- **Copying frames through `glReadPixels` may be too slow on Mali.** The dma-buf path in step 7 is the fix,
  and it needs EGL work in both projects.
- **The glibc 2.35 floor rules out older handheld firmware.**
- **Cacao's SwiftUI is not Apple's.** Layout differences will show in the HUD. Budget time for side-by-side
  comparisons with the iOS screenshots.
