# The water in a heeled hold: a static numerical reference

**Not in gameplay.** The #81 measurement on `5182ddfc265f057a4709c63e8077a5dbbffb6322` showed identical roll for a dry and half-flooded schooner under identical forcing. This test-only branch gives a quantitative target for the missing **shift of the water already aboard**. It does not simulate a wave inside the boat, affect a save, or assume a free-surface correction is the whole answer for a damaged ship.

## Coordinates, signs and what is being compared

For Godot's positive roll about body +Z (as used by `navigation.pose()`), starboard goes up. Body (starboard x, up y) transforms to horizontal u = x cosθ − y sinθ and vertical v = x sinθ + y cosθ. Static liquid fills **v ≤ h**. Each communicating set of cross-sections gets a single horizontal head h found by solving the prescribed V. Separate sealed cells each retain their own volume; a seam between numerical strips is not a bulkhead.

Let (u₀,v₀) be the *rotated* centroid if this same water were frozen at its upright position; (u,v) the centroid of the statically redistributed water. Then the additional +Z gravity moment divided by ρg is **C = V(u₀−u)** in m⁴. Dry and genuinely pressed-up volumes have zero shift. An asymmetrically loaded sealed cell still has frozen weight moment −ρgVu₀; combining only free-surface corrections must never be used to erase a pre-existing static list. The extra moment is geometrically bounded by ρg times the smaller of occupied/empty volumes times the transverse section diameter, rather than a gameplay torque clamp.

The independent derivative used by an implicit roll integrator can be obtained without differencing water levels. At fixed V, dh/dθ is the free-surface mean horizontal coordinate. Changing the wetted region contributes minus the **centered** free-surface second moment I to d(∫u dV)/dθ; rotation contributes −∫v dV. Therefore **dC/dθ = I + V(v−v₀)**. I sums across a communicating cell *before* centering; isolated cells are centered separately. The derivative can decline and become negative as the surface hits the roof, even while the moment still pushes the vessel farther over. At an exact slope discontinuity the tangent depends on the side approached.

`hold_liquid_oracle.gd` clips all oriented CCW sectional edges at a common head and integrates volume and first moments with Green's theorem. A safeguarded Newton solve uses the waterplane area for dV/dh; bisection is its fallback. Run offline: this deliberately rebuilds oriented polygons and performs iterative clipping, not an unmeasured per-frame algorithm for a small laptop. Empty/full checks and the exact upright shift are handled separately. Invalid negative/overcapacity volumes are rejected, not silently lost.

## Geometry and loading

The hull-constrained **authored** design uses one open hold, not a claim about the layout of a historical schooner. Its 12 z offsets/half-breadths are in `hold_liquid_hull.gd`, provided by the companion measured-shell architecture audit; linear interpolation between stations, transverse closure at each end. These are proposed *interior* offsets inside the baked Aurora; intersecting the outer rendering mesh is not the same thing as discovering an existing internal bulkhead. Each section widens linearly from x=0, y=−1.40 m at the keel sump to ±b at y=−0.70 m, then remains at ±b to y=+1.05 m. No longitudinal divider is invented. Plan area 53 m²; 18.55 m³ below the sill; true volume to roof 111.30 m³. **76 m³ is the gameplay ingress ceiling, not a pressed-up tank.** A fixed-width 53 m² puddle down to a single drop would spuriously depress initial stability: here upright I below the sill is Iₘₐₓ(V/18.55)^(3/2). Above sill it is 57.32911 m⁴ until the roof. A 38 m³ and a 76 m³ fill give small-angle virtual GM losses of 0.3706 and 0.2975 m respectively (equal internal/external seawater density, displacement 116.68+V m³).

| Water | Heel | Increment relative to frozen water | Body (x,y) of water CG |
|---|---:|---:|---:|
| 38 m³ | +5° | +50.43 kN·m | (−0.132, −0.714) m |
| 38 m³ | +30° | +260.31 kN·m | (−0.687, −0.548) m |
| 38 m³ | +60° | +361.20 kN·m | (−1.030, −0.223) m |
| 76 m³ | +30° | +290.76 kN·m | (−0.382, −0.248) m |
| 76 m³ | +60° | +339.43 kN·m | (−0.511, −0.129) m |

ρ=1,025 kg/m³, g=9.81 m/s². Static roll only: no pitch, acceleration-induced tilt, forward slosh, permeability, air entrapment, dynamic impacts, capsize or sinking. Neither real vessel data nor a stability certificate. Consult IMO [MSC.267(85), 2008 IS Code, Part B 3.1.7–3.1.9 and Annex 1 2.1](https://wwwcdn.imo.org/localresources/en/KnowledgeCentre/IndexofIMOResolutions/MSCResolutions/MSC.267%2885%29.pdf): initial metacentric-height corrections and finite-angle transfer moments are distinct; the rectangular-tank formula is a small-angle check, not a replacement for finite-angle geometry.

## Where it could enter the game, and why it hasn't

The companion nominal dry budget is **an assumption**: total 119.6 t, body yG≈−0.559 m relative to the design waterline; yM≈+0.474 m, dry GM≈1.033 m, dry rigid roll k²≈5.39 m². These imply dry period ≳4.58 s before positive added inertia. Stock navigation uses 1.94 rad/s, or 3.24 s undamped. Do **not** infer a negative added inertia to label the stock period realistic. Do **not** simply add the above N·m to a normalized radians-valued load. Increased displacement, frozen water CG, immersed waterplane and inertia change together; a GM loss relative to a *frozen water* case doesn't prove net GM is lower than the dry case.

A later, explicitly **relative gameplay calibration**, if accepted:
1. Have `ship_damage` supply the existing retained V in m³, not another accumulating fill state. On a stock-dry boat use the current path unchanged. Precompute a small volume/heel response table against this oracle; use a C¹ representation where the returned derivative is the derivative of the same moment, not a separately interpolated curve. Test interpolation, quadrature and the low-volume corner. Don't clip the angle and silently kill its slope outside the tabulated range.
2. Derive a frozen-water righting reference at the same displacement, vertical CG and chosen keel/roll-axis convention. One deliberately simplified relative prototype can use K_frozen/K_dry times stock R₀(θ)=θ(1+1.45θ²), minus ρg C/K_dry, with K_dry = dry displacement mass·g·dry GM. This preserves dry equilibrium but only calibrates frozen righting slope near zero; the cubic is an authored continuation, not a calculated finite-angle hull GZ. Prefer the actual frozen GZ curve when it is available.
3. In both the initial equilibrium Newton solve **and** implicit dynamic roll step replace the restoring function and its tangent together. Keep fluid sliding torque separate from sail/wave loads and existing draft heave. If modeling wet inertia, scale the existing dry acceleration by J_dry/J_wet and check entrainment/damping assumptions explicitly. A physically absolute alternative requires an independently validated dry inertia/damping retune. No damping hack or duplicate GM subtraction.
4. Reject/withhold an integration candidate if the total small-angle stiffness, bounded pre-capsize range, or implicit denominator fails the finite-angle sweep. Do not clamp negative GM to conceal a mass/balance mismatch; put any genuine unstable/capsize regime in a separate design. Recheck 30/60/120 Hz *dynamics*, pump/drain, pause/save/rebase, held-load mirror, wave/sail invariance, dry parity and per-tick CPU cost. This branch's cadence test concerns evaluation of a prescribed fill, not integration or real-device FPS.

## Reproduction

From the repository root with official Godot 4.7.2 stable:

```sh
godot --headless --path . --script res://tools/qa/hold_liquid_analytic.gd
godot --headless --path . --script res://tools/qa/hold_liquid_hull.gd
```

On Linux `4.7.2.stable.official.ed1daf0bf`:

- 989 checks on rectangular open/divided tanks (including 1/n² reduction), connected-strip invariance, unequal isolated fills, centered-difference tangents, dry/pressed-up parity, tiny residual air/water, both signs, off-center frozen list, finite-angle analytic centroid to 89.999°, and common times at 30/60/120 Hz. Maximum swept volume residual 3.18×10⁻¹² m³, tested tangent discrepancy 6.58×10⁻⁸ m⁴/rad.
- 1,315 hull checks. 11 fill levels from 0.00001 to 111.29 m³; angles to ±75°. Across 1/2/4/8/16/32 midpoint sub-strips **per station interval** the successive maximum absolute moment changes were 0.110906, 0.027275, 0.006691, 0.001680, 0.000420 m⁴ (last ≈4.22 N·m). Finest grid had 352 slices. Maximum volume error 6.70×10⁻¹¹ m³, largest finite-difference tangent discrepancy 1.16×10⁻⁵ m⁴/rad. Upright reference I from exact continuous integration of widths: 57.32910758 m⁴.
- Pure headless geometry tests, no claimed real OS/GPU playtest and no change to the baseline game's behavior.
