# Profile Economy with the unified living sea

Use this alongside `foundation_perf.py`, not instead of it. The older benchmark intentionally isolates five fixed weather/camera scenes with `--qa`; it does not turn on the live encounter scheduler or automatic climate. This script runs the real `main.tscn` with the player's live scheduling, currents, daylight, sea simulation and chart. `--qa` prevents normal player preferences from being read/written; `--live` enables shipping gameplay. It never loads, restores or overwrites a player's voyage.

**Run from a fully imported, pinned checkout with the official Godot 4.7.2 editor executable.** Choose a new absolute output filename in an existing directory. On macOS the shell example assumes the official Godot.app installation; on Windows substitute the editor .exe and an absolute JSON path.

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . --fullscreen --disable-vsync --audio-driver Dummy \
  --script res://tools/qa/unified_neo_voyage.gd -- --qa --live \
  --neo-report="$HOME/aurora-live-cold.json"
```

For a **simulation-only** CI check (works without a display; no FPS or GPU result):

```sh
godot --headless --audio-driver Dummy --path . \
  --script res://tools/qa/unified_neo_voyage.gd -- --qa --live --route-only \
  --neo-report="/tmp/aurora-live-route-1.json"
```

### Read the report

- The route starts Economy before the actual scene initializes. It opens and closes the marine chart with Tab, waits for naturally scheduled encounters, and presses F through the normal input route to observe a bottlenose pod and a humpback. No animals are summoned. The route fails if either observation is missing, the chart no longer toggles, the new encounter scheduler/currents are off, the drawable changes, or the voyage stops advancing. There are 2,100 fixed-work frames at 1/30 simulated second each, with the ordinary two 60 Hz ship ticks per frame.
- `scene_load_instantiate_ms` and `scene_ready_ms` time those two sections of the new process; `harness_to_first_draw_ms` includes the first completed render callback **after the harness began**, not OS startup, security verification, seated-player input latency, display scanout or audio initialization. Cache state is not controlled by the tool. Run a normal fresh launch and repeat in a new process to investigate first-run versus warmed driver/OS caches.
- Hardware mode only: per-view (sailing/chart/pod/whale) first callback interval, p50, p95, p99, max and over-budget frames. No first-use spikes are trimmed. The chart-open input and the first encounter frame belong to their new view. Medians are not *average FPS*. Screening targets: p95 ≤33.33 ms, p99 ≤50 ms. Root-visible draw/primitive counters can omit shadow, secondary viewport and compute passes; a renderer-reported memory value of zero means unavailable/zero, **not zero GPU cost**. Low-frequency counter collection itself has a cost. Do not compare windowed with fullscreen, different devices/power modes or different actual drawable sizes.
- The sim-only mode collects live visit counts, view coverage and pool structure. Its startup timings use a dummy renderer. It emits **null** for all GPU frame-time results. Physical GPU identification, a real drawable and Forward+ are mandatory for hardware mode.
- A real MacBook Neo acceptance test still needs a native arm64 export launched normally from Finder under default security, a controllable deck, visuals and actual input on a sustained voyage. Sign/notarize for ordinary distribution as appropriate. An editor/script result, headless run, ad-hoc signature or resource seal is not that sign-off. Record source/PCK revision, macOS, hardware, backend, power and launch context alongside the JSON.

### Why include impact capacity?

At baseline `ca062035`, the added surface impact pool reserves 8 × 3,680 3D MultiMesh transforms and custom colors at setup, even when no pool is visible. A single Economy whale splash requests at most 781 visible instances; the hull/wildlife *simulation* is not reduced. The report separates reserved slots, currently visible slots and instantiated pool nodes. These are structural counters, not VRAM or pixel measurements. No runtime quality setting is changed here.

On a Linux cloud CPU with the **dummy renderer** in official 4.7.2, an isolated reproduction of the pool's initialization loop (11 alternated full/short runs, not an end-to-end game benchmark) took median 5.86 ms for 8 × 3,680, versus 1.22 ms for 8 × 781. Each slot uses a 3D transform (12 floats) and custom color (4 floats); the difference is **1,484,288 bytes of nominal instance data** before renderer allocation overhead, not measured VRAM. It would avoid 46,384 setter calls on initial creation. This cost occurs at pool setup (also called by encounter restart), not every frame. Do not change the animal scheduler or reduce the maximum number of concurrent cues to achieve it. A future optimization should cold-allocate only what Economy needs, preserve the original seeded first N custom colors **for each pool**, and expand before a larger cue on promotion, retaining capacity on downgrade. It needs actual first-impact and promotion hitch checks in a drawable run before adoption.

At `ca062035` the official 4.7.2 sim-only route completed all 2,100 frames: 1,086 sailing, 90 chart, 400 observing the pod and 524 observing the whale. All three scheduled species visited once. One-second structural samples found 29,440 reserved slots, at most 1,562 visible impact instances and 265 scene nodes. These numbers are a reference observation, not exact pass thresholds for future content. No native Mac device or physical GPU result was available.
