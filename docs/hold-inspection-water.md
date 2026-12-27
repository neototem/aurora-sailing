# Inspecting water through the hold hatch

This optional component draws the **water already in the connected hold**, not
another flood model. The baseline alone has no openable hatch. Integrate with
a real deck opening, lining and exterior-water exclusion before enabling it.

Instantiate `res://code/hold_inspection_water.gd` as an identity child of
the ship, lazily on first wet, visible inspection. Only while inspecting, call
`refresh(damage.flood * damage.MAX_FLOOD_M3, nav.attitude.z)`. In the stock
yaw × pitch × roll pose, `atan2(ship.basis.x.y, ship.basis.y.y)` also recovers
the signed roll before a 90° pitch. Call `conceal()` when the aperture is
closed. Passing zero dries the mesh; the next nonzero state reconstructs it.
There is no node process, clock, collider, pump command or physics write.

## Geometry and appearance

The 12 transverse offsets, Y limits and breadth factor reproduce
[the hold reference](../tools/qa/hold_architecture/hold_reference.json).
For any candidate level, slice the five-sided section into three triangles
with exactly integrable submerged fractions. Split the longitudinal integral
at each moving chine/roof crossing; adapt a three-point Gaussian rule where
an almost-parallel V flank needs refinement. Safeguarded Newton with the
waterplane area as derivative gives the level at the prescribed volume.
Dry means **no surface**. At 76 m³ the hold still contains air.

Intersect the plane with each finite transverse polygon. The V lining is
bilinear between stations, not a box: a chord of its waterline can cut the
wall. Limit the middle strip against both quadratic edge clearances using
their Bernstein coefficients, then refine steeply curved wet/dry boundaries.
The result is a thin, connected, conservatively inset triangulated surface.
The same volume can pool on one side and leave the middle of the hatch dry.

The material derives optical thickness from the five actual section
halfspaces, so a thin film shows more timber than deep water. Fresnel and
depth tint are local approximations. No new screen/depth buffer, refraction
pass, clock, shadow caster or reflection viewport. There is no simulated
wave train inside the hold, pitch-driven redistribution or claim of
time-resolved slosh. It follows the existing roll-equilibrium model.

## Verification

From the project root, run `godot --headless --path . --script
tools/qa/hold_inspection_water.gd` (Godot 4.7.2). On Linux, the standalone
component passed 106,562 checks: 190 fixed-volume/heel combinations from
10 mL to 76 m³ and −179° to +180°, including upright, ±90°, the V-flank
transition and roof contact. Versus the separate 48-subdivision sectional
oracle, maximum head difference was 0.6411 mm and maximum reconstructed
volume difference 0.0723 L. Worst footprint area discrepancy against the
continuous-volume derivative was 0.138%; worst sampled wall overshoot was
0.39 µm including float rounding; up to 632 triangles, one surface.

In the real main scene with a seeded damaged seam, existing hydraulics
admitted 112.853 L, then the physical pump removed 7.351 L in ten simulation
seconds after intake stopped. Repeated paused draws, practice repair and an
origin shift left no extra water. The fixture attaches the component itself;
this is not a claim of a tested keyboard-to-hatch path on this branch.
Renderer pixel appearance, native Windows/macOS operation and MacBook Neo FPS
are not established by these headless tests.
