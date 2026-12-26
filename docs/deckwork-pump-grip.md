# Working the common lift pump

At the helm, press E to stand up. Walk to the forward side of the pump, look at the ash brake and press E (or B+A). The two mittens close around different diameters of the same rotating wood. Releasing the work, walking away or changing station removes the arms. Turning your head does not rotate the pump or steer the arms. There is no camera movement, new control or pump-physics change.

The input station has always had a forgiving radius. Each arm appears **only if** it can reach its assigned grip through the entire stroke without stretching. At the far edge you can still operate the pump with the old controls, but you will not see a falsely attached hand. Step up to the wood for the complete two-handed stance. No model is loaded for an exterior-only voyage.

The original wheel mittens are refitted around the narrower, tapered brake in Blender, without shrinking the cuffs or hand width. A small, diagonally braced wool yoke joins the sleeves to the working coat. Every drawn pose solves two fixed-length bones per arm from the live brake transform; no second animation clock. No shadows or reflection copies of this first-person geometry.

![CPU Blender study of the measured first-person eye and actual pump, hands and nearby coachroof triangles](../tools/blender/deckwork_pump_study.jpg)

*Offline CPU study, not a screenshot. Neutral lighting/material on the surrounding hull cut; the full game includes the rest of the vessel, textures, sea, sky and HUD.*

## Verification

From the project root, import with official Godot 4.7.2, then:

```sh
AURORA_PUMP_TRACE=/tmp/aurora-pump-poses.json godot --headless --audio-driver Dummy --path . \
  --script res://tools/qa/deckwork_pump_grip.gd -- --qa
blender -b --python-exit-code 1 -P tools/blender/deckwork_pump_sweep.py -- \
  . /tmp/aurora-pump-poses.json /tmp/aurora-pump-study.jpg
```

- Full game, routed helm departure and E/B+A: 29 checks, 241/241 planted samples per mitten. Actual outer-seat vertical travel 0.569 m; maximum measured attachment error 0.0022 mm, maximum segment-length error 0.00028 mm. Tested discharge, walking, far edge, menu, loss of focus, detached/externally driven pump, camera return, observation suppression and ship rebasing.
- Blender 4.3.2: all 241 recorded poses, both arms against all four pump meshes, arm against opposite arm, and the arms/shoulder panel against 4,861 nearby baked ship triangles. No tested triangle intersections. Closest sampled pad vertices 1.28–1.36 mm from the faceted handle; this small leather clearance avoids visible z fighting. These are sampled working poses, not an exhaustive test of all possible stances or weather.
- Existing 1,023-frame helm grip sweep, 495 body poses, deck route, wet footing, hull pump/mat, station sound and 138 baseline checks pass. No native Windows/macOS, physical GPU, FPS or human comfort claim.
