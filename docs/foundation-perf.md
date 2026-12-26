# Aurora: native frame evidence and Economy

## Just play on a weak Windows PC

No Blender, Godot editor, Python, Colab or internet is needed. Extract the whole Windows archive, including the PCK. Start **Aurora - Economy.cmd** or open PowerShell in that extracted folder:

```powershell
.\Aurora.exe --windowed --resolution 1280x720 -- --economy
```

If a previous saved fullscreen setting takes precedence, press F11. For a smaller test window, substitute `960x540`. Q cycles the three quality tiers. The Windows package uses Vulkan; select a working native driver for your adapter. Economy is a Forward+ profile, **not** an OpenGL port. There is no measured minimum GPU or FPS guarantee for this game yet. On a Mac, the equivalent is `open ./Aurora.app --args --windowed --resolution 1280x720 -- --economy`.

Economy scales the **3D** pass to 0.67 of each axis (about 45% as many pixels as full resolution); text and controls stay at display resolution. No MSAA, SSAO, glow, planar reflection updates, spindrift draw or GPU wake dispatch. It keeps real wave buoyancy, sail/helm input and wildlife behaviour, with a 196-subdivision ocean grid and 18 rendered mackerel in a 192×192 atlas, not zero animals. On this branch an Economy-only session never creates the two optional 512×512 RGBA16F wake textures (4 MiB of raw texels total) or their pipeline. Switching up later prepares them once; switching back down retains them for instant reuse without dispatch. This is a resource budget, **not** a measured speedup or total VRAM figure.

## Reproducible developer test (no paid service)

Use an interactive physical Windows/Mac GPU, its native graphics driver, full source checkout, Python 3.9+, and the official Godot **4.7.2 stable** editor. No export templates, Python packages or profiler required. Open the checkout once or let the runner import. Use a clean checkout for comparable evidence; source revision, dirty state and harness hashes are recorded. If using macOS, pass the editor executable within Godot.app (not the .app directory). No audio certification: the runner selects the Dummy audio driver, not the dummy graphics driver.

Windows PowerShell, from the checkout (replace the example editor path):

```powershell
py -3 tools/qa/foundation_perf.py --godot "C:\Tools\Godot\Godot_v4.7.2-stable_win64.exe" --out ..\aurora-low-A
```

macOS:

```sh
python3 tools/qa/foundation_perf.py --godot /Applications/Godot.app/Contents/MacOS/Godot --out ../aurora-low-A
```

Defaults: **Economy, 1280×720 window, no frame cap requested**, no forced High-tier supplementary jobs. Keep the game focused, leave controls untouched, unplug other controllers, log power mode/driver version and display scaling. On weak hardware try the same command with `--resolution 960x540`. On better hardware use `--tier 2 --resolution 1600x900 --deck-proof` for the full upper-tier comparison. The optional deck probe adds matched calm, fresh, storm and storm-with-salt-film-disabled views at its fixed High quality; never benchmark these as Economy. To test dormant-wake allocation plus Medium promotion/restart directly:

```sh
godot --path . --windowed --resolution 960x540 --audio-driver Dummy --script res://tools/qa/integration/ocean_compute.gd -- --qa
```

**Compare commits:** keep the runner/scripts from this branch. Supply `--project ../reference-checkout` for run A, then `--project ../candidate-checkout --out ../aurora-low-B --compare ../aurora-low-A` for run B, with the same common flags. This targets INTERACTION (00b5f9ff) and descendants with its controls and wet deck; do not silently compare older, incompatible gameplay. Warm driver caches the same way; run at least three alternating A/B pairs for a performance decision. Measure the native export separately before declaring shipped Windows or Mac performance.

**No physical GPU?** `--route-only` runs the same five simulation/input paths headless and saves CPU checkpoints only. A normal benchmark rejects headless, Compatibility, software, unknown, and virtual adapters; a refusal is **not** a visual pass. Colab can run offline numerical work or prepared asset-generation scripts. Its [published FAQ](https://research.google.com/colaboratory/faq.html) says hardware is subject to availability; a notebook GPU is not evidence for an interactive Windows Vulkan or Mac native player on the target machine. The engine's [system requirements](https://docs.godotengine.org/en/stable/about/system_requirements.html) are not Aurora performance promises.

## What this measures

- Five independent, seeded starts of the real `main.tscn`; outside/hull in sun, bow looking toward the low sun, legal bow view aimed at the natural shoal, manual helm through a squall, illuminated rig at night. Each advances the real game once by 1/60 s per rendered frame; 90 warm-up + 240 measured intervals. No fictitious 60 FPS: 1/60 is a *simulation* step.
- Keyboard C switches actual stations; squall inputs K, J, D, V must take/ease, haul, steer and restore assisted sheet control. A warm-up shot records the manual HUD; no screenshot readback or disk writes during measured frames. A fish-in-frustum and shoal-visibility check is **not** a pixel visibility assertion: also inspect the matched frozen “on/off” images and the “on/on” settling difference.
- `routes.json` includes every wall-clock frame interval, current viewport render CPU/GPU readings, revision context in `source.json`, plus physics/camera state. `summary.json` lists p50, p95, p99, maximum and time-budget exceedance counts. Wall time is the interval between rendered-frame callbacks, including gameplay/engine waits, **not** scanout/photons or pure GPU time. Root viewport CPU/GPU timings exclude other viewports and compute; a missing/zero timing series is marked null, never “0 ms GPU”. See [RenderingServer measurement semantics](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu). Driver/compositor-enforced V-Sync may still apply despite [`--disable-vsync`](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html).
- `compare.html` is local and uses relative PNG links; keep both run folders for paired viewing. Numeric p95 deltas are withheld for known environment/route mismatches. Inspect logs for warnings; engine and shader errors or a shader warning fail the run. Do not infer wet timber, readable fish or attractive light from non-empty images. Inspect stratified wet/dry wood, fish beneath reflections, foam, light clipping, horizon aliasing, night rig, HUD readability and jitter in motion. Keep both the target resolution and actual output size with results. No screenshots, FPS or verdict are synthesized by a headless run.
