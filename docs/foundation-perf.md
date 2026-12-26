# Aurora: native frame evidence and Economy

## Economy: MacBook Neo and other entry-level PCs

No Blender, Godot editor, Python, Colab or internet is needed. Extract the whole Windows archive, including the PCK. Start **Aurora - Economy.cmd** or open PowerShell in that extracted folder:

```powershell
.\Aurora.exe --windowed --resolution 1280x720 -- --economy
```

If a previous saved fullscreen setting takes precedence, press F11. For a smaller test window, substitute `960x540`. Q cycles the three quality tiers. The Windows package uses Vulkan; select a working native driver for your adapter. Economy is a Forward+ profile, **not** an OpenGL port. There is no measured minimum GPU or FPS guarantee for this game yet. On a Mac, the equivalent is `open ./Aurora.app --args --windowed --resolution 1280x720 -- --economy`.

Economy scales the **3D** pass to at most 0.67 of each axis, capped at a nominal 1280×750 backing target (0.1 minimum scale for extreme viewports). Text and controls stay at display resolution. This ceiling also follows window/fullscreen resize, and does not affect Medium/High. On the MacBook Neo’s [2408×1506 screen, A18 Pro 5-core GPU, 8 GB unified memory and 60 GB/s bandwidth](https://www.apple.com/macbook-neo/specs/), previous fullscreen Economy would nominally render ≈1613×1009 3D pixels. New target ≈1199×750, ≈45% fewer 3D pixels than previous Economy; sampling, shading, buffers and UI upscaling have other costs, so this is **not** a measured frame-rate improvement. No MSAA, SSAO, glow, planar reflection updates, spindrift draw or GPU wake dispatch. It keeps real wave buoyancy, sail/helm input and wildlife behaviour, with a 196-subdivision ocean grid and 18 rendered mackerel in a 192×192 atlas, not zero animals. On this branch an Economy-only session never creates the two optional 512×512 RGBA16F wake textures (4 MiB of raw texels total) or their pipeline. Switching up later prepares them once; switching back down retains them for instant reuse without dispatch. This is a resource budget, **not** a measured speedup or total VRAM figure.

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

Defaults: **Economy, 1280×720 window, 30 FPS target work per frame, no frame cap requested**, no forced High-tier supplementary jobs. Keep the game focused, leave controls untouched, unplug other controllers, log power mode/driver version and display scaling. For the actual Neo acceptance test, add `--fullscreen --target-fps 30` (the requested window size is ignored; recorded viewport pixels are authoritative). Do not use a smaller window to certify native fullscreen. On weaker hardware try the same command with `--resolution 960x540` to distinguish GPU pixel pressure. The optional `--target-fps 60` measures the real 60 Hz simulation workload per frame. On better hardware use `--tier 2 --resolution 1600x900 --deck-proof` for the full upper-tier comparison. The optional deck probe adds matched calm, fresh, storm and storm-with-salt-film-disabled views at its fixed High quality; never benchmark these as Economy. To test dormant-wake allocation plus Medium promotion/restart directly:

```sh
godot --path . --windowed --resolution 960x540 --audio-driver Dummy --script res://tools/qa/integration/ocean_compute.gd -- --qa
```

**Compare commits:** keep the runner/scripts from this branch. Supply `--project ../reference-checkout` for run A, then `--project ../candidate-checkout --out ../aurora-low-B --compare ../aurora-low-A` for run B, with the same common flags. This targets INTERACTION (00b5f9ff) and descendants with its controls and wet deck; do not silently compare older, incompatible gameplay. Warm driver caches the same way; run at least three alternating A/B pairs for a performance decision. Measure the native export separately before declaring shipped Windows or Mac performance.

**No physical GPU?** `--route-only` runs the same five simulation/input paths headless and saves CPU checkpoints only. A normal benchmark rejects headless, Compatibility, software, unknown, and virtual adapters; a refusal is **not** a visual pass. Colab can run offline numerical work or prepared asset-generation scripts. Its [published FAQ](https://research.google.com/colaboratory/faq.html) says hardware is subject to availability; a notebook GPU is not evidence for an interactive Windows Vulkan or Mac native player on the target machine. The engine's [system requirements](https://docs.godotengine.org/en/stable/about/system_requirements.html) are not Aurora performance promises.

## What this measures

- Five independent, seeded starts of the real `main.tscn`; outside/hull in sun, bow looking toward the low sun, legal bow view aimed at the natural shoal, manual helm through a squall, illuminated rig at night. Each advances the real game by 1/30 s (two fixed 60 Hz simulation ticks) per rendered frame for the 30 FPS target, or 1/60 s per frame for the 60 FPS target; 90 warm-up + 240 measured intervals. This is a *fixed simulation workload*, not a synthesized FPS. No physics, ship damage or animal behaviour is simplified to pass.
- Keyboard C switches actual stations; squall inputs K, J, D, V must take/ease, haul, steer and restore assisted sheet control. A warm-up shot records the manual HUD; no screenshot readback or disk writes during measured frames. A fish-in-frustum and shoal-visibility check is **not** a pixel visibility assertion: also inspect the matched frozen “on/off” images and the “on/on” settling difference.
- `routes.json` includes every wall-clock frame interval, current viewport render CPU/GPU readings, revision context in `source.json`, plus physics/camera state. `summary.json` lists p50, p95, p99, maximum and time-budget exceedance counts. Wall time is the interval between rendered-frame callbacks, including gameplay/engine waits, **not** scanout/photons or pure GPU time. Root viewport CPU/GPU timings exclude other viewports and compute; a missing/zero timing series is marked null, never “0 ms GPU”. See [RenderingServer measurement semantics](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu). Driver/compositor-enforced V-Sync may still apply despite [`--disable-vsync`](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html).
- Renderer-reported texture/buffer/total allocation is sampled outside each route’s timing window. Zero means unavailable/zero reported, not proof of zero memory use; the total already includes both components. These are not process peak RSS and must not be added to process memory on unified-memory Macs. Aurora’s three existing raw wave containers alone total 65,667,072 bytes (≈62.6 MiB), and CPU displacement arrays, imported textures, meshes, framebuffer allocations, driver overhead and OS consume additional memory; no total-fit claim without hardware measurement.
- `compare.html` is local and uses relative PNG links; keep both run folders for paired viewing. Numeric p95 deltas are withheld for known environment/route mismatches. Inspect logs for warnings; engine and shader errors or a shader warning fail the run. Do not infer wet timber, readable fish or attractive light from non-empty images. Inspect stratified wet/dry wood, fish beneath reflections, foam, light clipping, horizon aliasing, night rig, HUD readability and jitter in motion. Keep both the target resolution and actual output size with results. No screenshots, FPS or verdict are synthesized by a headless run.

## MacBook Neo minimum acceptance (objective, not a measured result)

- Use the actual 8 GB A18 Pro, a current macOS/driver and native arm64 game export; test both battery and plugged in. Economy, fullscreen at the laptop's actual drawable size, target ≈1200×750 3D with native UI. Log renderer/API and quality; do not silently test under Compatibility or software rendering.
- Five short fixed-work routes: p95 ≤33.33 ms and p99 ≤50.0 ms in each is the initial 30 FPS budget; the report includes both booleans. Repeat after the machine has warmed up. A 60 FPS bonus uses `--target-fps 60`, p95 ≤16.67 ms and p99 ≤25 ms. Use 60 Hz native physics in both. These percentile budgets are screening evidence, not a guarantee of sustained FPS.
- A real minimum-platform sign-off also requires at least 15 minutes in the exported game with actual frame pacing, changing weather and light, manual controls, deck traversal, fish/wildlife and rig failure. Inspect hitching, shader errors, visible scene integrity and Activity Monitor memory pressure/swap. Use native profiler/allocation measurements if there is memory pressure or increasing process footprint across repeated voyages/quality changes. Verify stable memory and no swapping-induced stutters; don't certify a machine from this short editor-script benchmark alone.
- Compare Medium and High visually on suitable hardware; preserve their prior scales (0.83 and 1.0). Previous saved quality remains authoritative. Select Economy explicitly on Neo; no guess from device model strings or automatic hardware-based override.
