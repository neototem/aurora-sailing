# Footing on an overtopped deck

Only water that overtops the solid cap rail and reaches the sailor's **local** boards changes their footing. The walker reads the same 17 port and starboard stations that supply the deck material and footstep audio. There is no extra water simulation, water-height query or GPU texture read. Merely raising the storm setting, taking water into the hold, or standing on the dry side of a wet ship does not slow the walk.

For each of two support patches spaced 21 cm apart, the walker interpolates the local front between adjacent stations, with a finite sole width at the contact edge. If a nominal foot would enter a blocked fitting, its sample stays at the accepted stance. The less secure patch carries slightly more weight. Residual damp wood shortens the step less than a free sheet. A real local incline (deck crown, sheer and live attitude) adds caution. The dry route, body solve, helm and work-station controls are unchanged.

This models **deliberate bracing**, not a measured boot friction coefficient or a fall simulator. The wet-only top speed penalty is capped at 36% on top of pre-existing grade and direction effects. Startup acceleration is gentler; stopping is not delayed. Footfall phase still advances only with collision-admitted travel. No involuntary sideways slip, idle drift, camera jolt, or hidden movement into fittings.

Run the focused regression:
```
godot --headless --audio-driver Dummy --path . --script res://tools/qa/seafarer_wet_footing.gd -- --qa
```

In a controlled 3 s side-deck passage from rest, dry / damp / film distances are 4.07 / 3.82 / 3.07 m; mean completed footfall spacing is ~0.71 m dry and ~0.61 m under continuous film. The same route with a 20° cross-slope and free film covers ~65% of its own dry, heeled distance. A separate live test sets a gale, without moving the water or hull to induce contact. It traverses reachable deck cells to the first suitable one-sided wave footprint, then compares normal routed W onset with a dry walker at the exact same pose. It also checks cadence across 30/60/120 Hz, drying, wall blocking, pause and floating origin. These are deterministic gameplay and source checks, not a physical-device or visual-comfort certification.
