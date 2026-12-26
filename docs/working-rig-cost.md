# Torn headsheet CPU cost

Base: `6d531530ca8f3ec7c3d7a0fd084f7d1f0a91bf96` (UNIFIED), Godot
`4.7.2.stable.official.ed1daf0bf`, Linux x86-64 (AMD EPYC 9V74), headless, dummy audio.
This is a damage-state CPU optimization, **not** a visual change, GPU
benchmark, frame-rate claim or MacBook Neo certification.

Three released jibs can run 360 distance constraints per 60 Hz tick
(three lines × 12 segments × ten alternating sweeps), in addition to contact
and rig presentation. Keep the same two fixed ends, masses, arithmetic,
constraint order, swept contacts, and free-eye geometry. The solver now holds
typed local buffer references and reads the previous particle's floor once
rather than consulting the unchanged contact field again in each sweep. A
13-double scratch buffer (104 bytes of elements per released jib) is sized
only when the existing torn rig is prepared. It is overwritten every step:
no save format, coordinate system or invalidation dependency.

## Matched evidence

The probe loads the real main scene, uses its ship and damage owner, then
poses the tested system explicitly and deterministically. This isolates rig
cost; it is not pretending that the fixture navigates the vessel by hand.
For sustained sailing additionally run the existing live suites below.
Matched copies of the verified 477-blob base and its Godot asset import; same
QA probe and binary on both. Only one production script differs. Alternate
the order of fresh processes, discard the first 240-update warm-up per route.
Probe work and parity hashing are outside the narrow wall-clock timing.
Optional Linux scheduled CPU includes the whole **matched QA loop**: inputs,
ship update, and occasional state sampling. It removes descheduling time,
but it is not a measurement from a physical target device.

| Route | Scheduled CPU, µs per matched tick (base → new) | Change |
|---|---:|---:|
| Intact / dry | 100.00 → 116.42 | +16.4% time |
| Intact / tacking and reefing | 116.66 → 116.67 | +0.0% time |
| All three jibs released | 658.29 → 499.98 | +24.0% reduction |
| Three released + deployed mat and working pump | 683.34 → 499.96 | +26.8% reduction |
| Outer jib stowed; two released | 516.66 → 383.26 | +25.8% reduction |

Five alternating process pairs give **30 measured 240-tick batches per side per route**. For the narrow wall-clock timing around `apply_damage` and `update_ship`, the three-released-jib median was 657.34 → 493.82 µs/tick; the mat + pump median was 679.21 → 494.64 µs/tick. This time includes any descheduling of the main thread.

An independent full-parity pass compares every tick of all five 1,680-step
routes: all released sheet nodes' current/previous positions and rest
lengths, stow/visibility, clew uniform, thimbles, selected sheave/runner/
tackle transforms, rudder, three pump parts, mat phase and bow opening. The
same binary on the same architecture produced the same bytes for every
route. Hash values need not be portable between architectures.

Counted separately, without timing, by adding one counter to the real
foredeck lookup: across 1,680 torn/storm updates, **864,920 → 614,517**
queries; partially stowed **603,307 → 409,678**. Dry and tack made no
torn-cord queries on either revision. Intact sailing does not enter the
modified solver. The isolated processes showed a slower dry control, so we
also instantiated both real ships in the **same** process and alternated the
order every 240 updates: two independent processes, 40 measured batches
per side per route per process. Dry narrow wall time changed -0.36% and
+1.84%; tacking changed -0.41% and -0.08%. No intact speedup claimed.

## Reproduce

With two complete, imported checkouts, run from the candidate:

```sh
python3 tools/qa/working_rig_compare.py /path/to/godot /path/to/base /path/to/candidate --pairs 5
godot --headless --path . --audio-driver Dummy --script res://tools/qa/working_rig_intact.gd -- --qa --rig-reference=/path/to/base/code/ship.gd
godot --headless --path . --audio-driver Dummy --script res://tools/qa/immersion_clew.gd -- --qa
godot --headless --path . --audio-driver Dummy --script res://tools/qa/unified_rig_restore.gd -- --qa --live
```

The comparator fails on script diagnostics, missing routes or unequal
state signatures. It intentionally has no flaky speed threshold. The
Linux CPU column is optional elsewhere. Intact/damaged game boot, normal
storm tearing, pause, 30/60/120 Hz, checkpoint/rebase, damage-control mat,
manual pump, hardware placement and repair remain covered by the existing
project QA: the 68-run candidate suite completed with zero errors or warnings,
including 18,061 loose-clew checks, 138 checkpoint checks, 300 rigging
states, 25 integrated mat checks, 22 integrated pump checks and a 1.30 km
live simulation route. No meshes, LODs, materials, station coordinates, navigation or
audio have changed.
