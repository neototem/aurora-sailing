# Does a flooded hold change the schooner's roll?

**Baseline:** `fa675170b5e678317f320a87f621ef95970962cd` (DECKWORK). **Decision:** retain the existing gameplay physics until a hold layout and dry stability calibration are authored. The simulation already changes draft and translation. It does **not** directly change transverse restoring moment when loose water shifts. This audit adds no runtime code.

## What the current boat does

Official Godot 4.7.2, actual baked ocean and `main.tscn`, Linux headless. The test loads an intact, closed-seam vessel and *prescribes* 0 or 38 m³ of retained water, so hydrostatic effects are distinguishable from progressive ingress. At the game's seawater density this is **38.95 tonnes**, not 38 tonnes. These are controlled experiments, not estimates of how much water this vessel would spontaneously ship.

| Three-minute held gale reach | Rolled peak* | RMS roll* | Mean speed* | Sail failed |
|---|---:|---:|---:|---:|
| Full canvas, dry | 37.09° | 19.68° | 3.20 m/s | 74.75 s |
| Full canvas, 38 m³ | 37.34° | 19.51° | 3.29 m/s | 74.00 s |
| Quarter canvas, dry | 29.19° | 13.92° | 3.00 m/s | No |
| Quarter canvas, 38 m³ | 28.21° | 14.00° | 2.98 m/s | No |

*Actual game drive at 60 Hz; helm inputs and observations at 4 Hz. Peaks are sample peaks, not continuous maxima. Each voyage has 10,800 physics steps. The reefed vessel's lower observed peak with water does **not** imply flooding improves stability. Different surge acceleration and immersion produce different paths, sail loads and encounters with crests.*

Under **identical** captive forcing (same fixed water plane, same applied sail-equivalent load, then a reversal), the dry and wet hulls settle at the same ±20.01793°. Their roll traces differ by exactly zero in both 1,800-step runs, while the wet waterline drops 0.44727 m. This isolates the missing coupling. The result is printed rather than treated as an invariant to preserve. See `code/navigation.gd` (`_equilibrium_roll`, `buoyancy`) and `code/ship_damage.gd` (`mass_factor`, `draft_offset`).

## What the actual hull constrains (and does not)

At the design waterline, the baked hull's transverse section integration gives area 84.959 m², beam 5.575 m and transverse second moment of area 157.609 m⁴. The existing loft regression puts displacement at 116.68 m³. These are geometry of the *exterior*, not the internal tank or ballast.

In `ship_damage.gd` the effective hold floor lies 1.05 m below the design waterline. With its constant hydraulic plan area of 53 m², 38 m³ puts the liquid surface at y = −0.3330 m **in hull coordinates**. At that level the exterior envelope has a 5.283 m maximum beam. For one illustrative centered compartment, inset each side by 0.10 m and take a symmetric longitudinal window until the strips cover 53 m². This fits a length of 11.622 m, max internal beam of 5.083 m and a free-surface moment of area of 95.485 m⁴ (400 and 800 longitudinal samples differ by 0.00012 m⁴). The footprint is fitted **only at this one fill level**; it is not a reconstructed tank or a capacity curve.

For equal seawater density inside and out, the small-angle *virtual* reduction in metacentric height (GM) is `sum(I about each separate free surface's own longitudinal centroidal axis) / (116.68 + 38.00)`. This compares loose water to the **same mass immobilised in the same upright position**, not a flooded boat to a dry boat. [Transport Canada's sail-training vessel guidance, TP 13313, Stability Information Manual](https://tc.canada.ca/en/marine-transportation/publications/tp-13313-standard-relating-design-construction-operational-safety-sail-training-vessels) describes the free-surface moment/displacement correction; its [Small Commercial Vessel Safety Guide, TP 14070, Stability](https://tc.canada.ca/en/marine-transportation/publications/tp-14070-small-commercial-vessel-safety-guide-2010) explains why dividing a hold changes that effect.

| Hypothesis at exactly 38 m³ | Lost GM relative to immobilised water |
|---|---:|
| One connected free surface in the illustrative footprint | 0.617 m |
| Same footprint, impermeable centerline division, equal fills | 0.160 m |
| Upper bound given only 53 m² of centered strips and the outer maximum beam | ≤0.797 m |

The upper bound follows from `∫ b³ dz/12 ≤ max(b)² · area/12`; it is **not** a best estimate. For the divided alternative the test subtracts the parallel-axis term for each side's *area centroid*. A simple quarter rule would be exact for a rectangle but not for this tapered footprint. Perforated subdivisions, a keelson, cargo or trapped pockets would justify different assumptions and time scales. Changes in buoyancy center, loaded KG and inertia from the added weight are distinct from the free-surface penalty. The game's dry oscillator frequency of 1.94 rad/s identifies stiffness **divided by** inertia, not either individually.

## Design inputs and release gates for a later gameplay change

1. **Author the compartment.** Define shell clearance, floor, crown, actual connected breadth/length versus fill, inter-cell flow and whether 76 m³ represents a pressed-full closed tank or just a limit in a vented space. A gameplay volume limit does not prove there is no free surface there. Fit the revised 0–76 m³ volume/head relationship or document a deliberate approximation; preserve measured existing inlet and pump behavior in their tested range.
2. **Anchor the righting scale.** Author dry and loaded mass distribution (including ballast) and plausible effective roll inertia, or supply a dry GM/GZ reference plus a roll decay test. The outer hull alone and its dry period do not identify GM. A physically grounded path computes the *incremental liquid-transfer* moment relative to immobilised water; do not count the added vertical mass twice. The equilibrium solve, dynamic restoring term and tangent stiffness must all use the same relationship.
3. **Integrate a tilted water surface at fixed volume.** Do not multiply the dry roll stiffness by a universal percentage or extrapolate a small-angle GM correction to a 37° gale heel. Bound the transferable moment by the water mass and available transverse lever, make it vanish for zero retained water, and test both nearly dry and near-capacity states at finite heel. A symmetric, noiseless hold must not generate a list when upright. Distinguish slow static pressure balance from unmodelled dynamic slosh or open flooding.
4. **Proposed numerical QA gates, not real-ship tolerances:** preserve the dry trajectory within 0.01° under matched forcing; conserve liquid volume within 0.1% in off-line tilt calculations; at small angles match an analytical rectangular reference within 2% for both one-cell and split-cell cases; probe both tacks at ±2°, ±10°, ±25°, ±40° for continuous bounded moments and finite stable time integration; use identical forcing at 30/60/120 Hz and rerun held-gale and reefed passages, pump/fother, pause and recenter tests. Don't prescribe the sign of peak heel between independently sailed voyages or silently clamp a physically unstable authored design into stability.

This is an isolated simulator audit, not a loss-of-stability/sinking feature, a small-craft stability certificate, a GPU test or a prediction for a real schooner.

## Reproduce

In an imported copy of the repository, run:

```sh
godot --headless --audio-driver Dummy --path . --script res://tools/qa/flood_roll_audit.gd -- --qa --live
```

The harness requires both test flags, uses disposable game state, reads `art/ship.res`, runs both captive tacks and four fresh full-game voyages, then exits nonzero on fixture/integration errors. It does not write a gameplay save.
