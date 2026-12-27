# Wildlife clearance in a live voyage

This is regression evidence for DECKWORK `fa675170b5e678317f320a87f621ef95970962cd`, not a new wildlife controller. Existing dolphin, whale and bird tests cover behavior, water crossings and design clearances. These two offline tools compare scheduled encounters with the *actual heeling and turning schooner*, including the imported hull and the rudder, instead of testing a body pivot against the design ellipse.

## Run

From an imported project (official Godot 4.7.2), with Blender's bundled Python + NumPy:

```sh
OUT="$(mktemp -d)"
for route in 0 1 2; do
    godot --headless --audio-driver Dummy --path . \
      --script res://tools/wildlife_audit/capture.gd -- \
      --qa --live --audit-dir="$OUT/$route" --route="$route" || exit 1
done
OPENBLAS_NUM_THREADS=1 blender --background -t 1 --factory-startup \
  --python-exit-code 1 --python tools/wildlife_audit/analyze.py -- \
  "$OUT/0" "$OUT/1" "$OUT/2"
```

`--qa --live` runs the real `main.tscn` without user preferences/saves. The harness advances the ordinary game update at 30 Hz (sailing still substeps at 60 Hz). It does not move the vessel, spawn wildlife or call animal controllers manually. Route 0 leaves the wheel alone. Routes 1 and 2 send opposite A/D rudder inputs during 5–23, 24–44, 47–59, 60–72, 77–90 s and lower/raise canvas at 10–15/17–26 s. All three end at 98 s. The speed changes come from the actual sailing simulation. Use fresh output directories.

## What was measured

- Fixed geometry: 146,692 triangles from the live `Hull and standing rigging` mesh. The separate moving rudder's triangles are queried in its current local pose. A Blender BVH gives distance to the nearest triangle surface.
- The first pass encloses the whole animal in a sphere around its rendered origin using all eight corners of its authored animated culling box (or expanded model bounds). A positive result is a conservative *lower bound*, not an exact closest distance. Near the hull, this intentionally over-reports potential contacts.
- The tighter pass reconstructs the bottlenose’s flipper, fluke, torso and arch vertex motion and the humpback’s shoulder feathering and 16-ring interpolated spine. Actual imported indexed triangles are assigned to rest-space slices. Each slice sphere contains all three *posed* vertices of every triangle assigned to it. Since the sphere is convex it encloses the entire triangle, not only its vertices. Unresolved slices trigger a whole-skin triangle-overlap test. The printed minima mix tight and broad bounds; do not interpret them as exact animal-to-ship distances.
- For birds the audit also tests the separate, moving visible MeshInstance3D gear: bounded sails using the four actual anchors and a displacement allowance for the shader, spars, sheets and fittings; hoop/roband lines receive an extra 0.5 m envelope. A nonpositive coarse result is inconclusive, not a collision. The negative control moves a copy of the posed dolphin clear of the ship; the positive control places it through a real hull face. Neither affects the game.
- The output retains route, frame, animal slot and (for rig tests) part name. Side/azimuth/waterline motion is retained by transforming through the ship's actual 3D transform. `analyze.py` fails on an incomplete route, failed controls, overlaps or unresolved clearance, rather than silently certifying it.

## Result on the reference commit

8,820 game updates; one naturally scheduled bottlenose pod, humpback and albatross on each route. The two steering routes produced 1 and 5 changes of sail tack, respectively; peak yaw was 15.3°/s, peak acceleration 1.05 m/s². Each route recorded a whale launch, blow and two water contacts. The unsteered route included 139 frames of active whale retreat. 5,076 bottlenose and 176 humpback poses needed the finer check.

| Species | Visible individual-frames | Minimum verified surface clearance on these routes |
|---|---:|---|
| Bottlenose dolphin | 17,775 | ≥0.52 m to baked ship / rudder; route 2, frame 963, swimmer 0 |
| Humpback | 2,021 | ≥4.28 m to baked ship / rudder; route 0, frame 2059 |
| Common dolphin | 629 | ≥1.22 m to baked ship / rudder; route 2, frame 2867, swimmer 2 |
| Kittiwake | 7,312 | ≥3.08 m to tested moving gear; ≥13.03 m to baked ship / rudder |
| Wandering albatross | 2,149 | ≥16.80 m to tested moving gear; ≥19.65 m to baked ship / rudder |

No sampled overlap or unresolved close pass. Do **not** infer continuous collision detection between frames or success across all seeds, sea states, damage variants or framerates. This is CPU geometry for the *intact* ship with shader-math reconstruction, not a GPU render, independent certification of every culling envelope, hardware performance test or perceptual playtest. Mackerel are an optical school atlas with an avoidance/depth response, not separate ship-contact bodies; they were not certified by this mesh audit. Water spray, blows and wakes are events; these measurements do not establish two-way collision forces or direct player interaction. No production change is justified by this run.
