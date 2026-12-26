# Offshore gulls

An original, kittiwake-like oceanic gull: a 1.046 m span, silver mantle, pale underside, ink-tipped swept hands, a lightly hooked yellow bill and tucked dark feet. It uses no downloaded model, texture, calls, or game assets.

**Geometry.** Rebuild the two opaque, vertex-coloured GLBs with Blender 4.3 using the command in `expanse_gull.py`. The slower near mesh has separate trailing feathers, head/eye/bill detail and a fan of tail feathers (2,956 triangles). The far mesh keeps the silhouette and painted tips (636). Both are one surface. A shared shader deforms the shoulder and wrist independently and sweeps the tips back during recovery; body geometry remains still. No textures, rig tracks or per-bird material copies.

**Flight.** Between one and three birds cross a fixed patch of sea, occasionally bending into a broad foraging arc. Encounters are sparser at night and in storms. The deterministic schedule advances only on the simulation clock. New flight paths use the ship position **only at encounter creation** (and subsequently for near-spar avoidance). The bird's axis follows the moving air, not its over-ground velocity. Airspeed and flapping effort increase into a headwind. This is a tuned behavior model, not a species or aerodynamics simulator. Two relevant GPS/accelerometry studies:

- Collins et al., [Coping with the commute: behavioural responses to wind conditions in a foraging seabird](https://doi.org/10.1111/jav.02057).
- Tremblay et al., [Time–energy budgets outperform dynamic body acceleration in predicting daily energy expenditure in kittiwakes, and estimate a very low cost of gliding flight relative to flapping flight](https://doi.org/10.1242/jeb.247176).

**Game integration.** Instantiate `code/seabirds.gd` as `seabirds`, add it after flora, then call `seabirds.step(nav,water,camera,quality,light_mode==3)` after flora's draw-world step. Forward the same local-origin translation to `seabirds.translate_domain(shift)` alongside other wildlife. Test `tools/qa/expanse_gulls.gd` with headless Godot 4.7.2; the optional `tools/qa/expanse_gulls_capture.gd` records two legal camera views from the integrated real scene. It does not move a bird or override the camera transform.

