# Aurora: where floodwater can actually go

**Offline reference design, not a runtime change.** A single V-bottomed cargo/bilge space fits the actual 21.5 m Aurora loft, reproduces the seam-pressure model, and avoids inventing watertight subdivisions. At 38 m³ its free surface reduces initial GM by **0.371 m** relative to the *same water fixed in place*. This is smaller than the 0.617 m midships demonstration in #81. The game's dry roll is also substantially quicker and stiffer at large heel than this weight budget and hull predict. Neither the old tuning nor the new design is an identification, survey or certification of a historical ship.

![Actual hull and proposed hold sections](hold_sections.svg)

## Geometry and assumptions

Source: PHYSICAL AUDIT `5182ddfc265f057a4709c63e8077a5dbbffb6322`. Measured input `art/ship.res` Git blob `d50d96cd7d68586c02d5c73af048bfe4ae8646f9`; the stock loft, physics, damage and QA blobs were also checked against that tree. The coordinate system is the **untransformed ship**: X starboard, Y up, Z aft; design sea level 0, molded keel datum −2.66 m. Do not substitute `navigation.ROLL_MOMENT`: it normalizes a nine-probe wave fit (m²); it is not the hull's waterplane second moment (m⁴).

The authoritative reference dimensions, load budget and optional cargo example are in [hold_reference.json](hold_reference.json). Between the two transverse ends at z = −8.70 and +8.10 m, linearly interpolate half-breadth b at these stations:

```
z, m:           -8.70 -8.00 -7.00 -6.00 -4.00 -2.00  0.00  2.00  4.00  6.00  7.00  8.10
b before scale:   .25   .49   .73  1.02  1.42  1.72  1.99  2.21  2.10  1.73  1.44  1.04
multiply every b by 53/52.646
section (x,y) m: (0,-1.40) (+b,-.70) (+b,+1.05) (-b,+1.05) (-b,-.70)
```

The lowest point is a **centreline suction gutter**, not a broad dry puddle. The inclined lower sides sit above fixed ballast and structure. A removable cargo grating can bridge the V without stopping transverse flow; do not turn grating, limber holes or frames into sealed longitudinal bulkheads. The broad inner side walls are under the deck; the upper area of 53.000 m² and centroid z = +0.7352 m are design constraints, not a traced historical hold. Upper walls and roof keep clear of the structural envelope. Floor, lining, grating and suction route are proposed, **not** meshes in the baseline game.

*Containment:* the script identifies all 5,984 original plating triangles in the baked asset, matching every corner to the loft within 0.49 µm. It checks both sides, not projecting fittings. For each plating triangle it clips its yz projection against every relevant station span and chine band. The plating is affine; the lower hold is bilinear, so minima of the clearance occur at polygon corners or quadratic edge extrema (an interior stationary point of a non-affine bilinear function is a saddle). Shared-face orientation, no external plating-sheet boundary entering the test rectangle and one covered area per side are checked. All 1,637 clipped patches per side cover exactly 41.16 m² in yz; minimum **lateral**, not normal, gap is 137.45 mm at the fore invert. This includes the end sections and the roof. The rounded section drawing is explanatory, not the containment test.

### Hydraulics, seam, pump and cargo

Upright, the area grows linearly from zero at the invert to 53 m² at the chine. V below the −0.70 m seam is **18.550 m³**, exactly the old 53 × .35 threshold. For V ≤ 18.55, y(level) = −1.40 + .70√(V/18.55); above it, y = −1.05 + V/53, exactly the old pressure-height relation. The effective scalar floor −1.05 is thus *not* the lowest board. The dry bow still cannot drain water below the lip. At the existing 76 m³ gameplay limit the surface is +0.384 m; the physical roof is +1.05 m. **111.30 m³** fills the space upright; at the cap it still contains 35.30 m³ of air. Do not erase its free-surface effect at the cap. A finitely heeled surface can touch the roof on one side before all air disappears; clip against the whole polygon.

The baked seam is centred z=−8.63 m, y≈−0.70, with a two-metre tapered crack, not a hole in the cargo lining. The cell crosses its longitudinal centre. A vented forebay with open frame limbers between the breach and interior is an explicit extra assumption. The aft portion discharges directly into the hold and the portion forward of the end communicates through the forebay; no dynamically modelled second tank or secretly equal-filled side pair. A later portrayal of the lining must actually provide a transfer opening large compared with the effective 0.125 m² full breach or add two-stage pressure loss and forebay volume. Existing hull QA does not establish that these passages exist. The neglected passage volume/flow delay matters most during the first litres.

The existing port deck pump needs a suction trunk to the gutter, not a barrel descending to a flat transverse floor. Keep its strokes, measured removal, signed exchange and mass conservation intact in a first roll-only prototype. If reconciling lift later, keep the existing *effective* spout y ≈ +1.80 m and drive head from the actual water surface. Below the seam its lift is greater than the old prismatic estimate (limit +0.35 m at zero; identical at and above 18.55 m³). This is **not** proof of exact visible spout height, priming, residual unpumpable water or performance. Heeled seam head and priming need their own QA, not a silent change here.

Reference condition: this central water volume is *empty of cargo* before damage; stores in the mass budget are elsewhere. A checked example load is two secured impermeable parcels, each 0.90 × 0.80 × 1.50 m, centres (±0.90,−0.25,+1.00), assumed effective density 0.70 t/m³. Both fit; together they add **1.512 t**, occupy **2.160 m³**, leave 109.140 m³ to the roof and retain centreline communication. This is not a cargo feature or loading instruction. With such cargo, subtract the **clipped immersed solids** from water volume and moments, add their mass/CG/inertia, and solve new draft/trim; the empty-plan hydraulic formula is no longer exact. Neither solid nor cargo mass may occupy the same water twice. Do not apply a guessed permeability to the whole ship.

## What the baked hull supports

At the design waterline, the outer-envelope integration converges (rows × longitudinal stations):

| subdivision | volume m³ | area m² | transverse I m⁴ | yB m | BM m |
|---|---:|---:|---:|---:|---:|
| 96 × 384 |116.689|85.008|157.652|−0.87645|1.35104|
|192 × 768 |116.691|84.921|157.585|−0.87639|1.35044|
|384 × 1536|116.692|84.924|157.585|−0.87638|1.35044|

This uses the game's solid-to-centreline outer-envelope convention, including protrusions; it is not a watertight scan. Independent stock mesh test, slightly different grid: 116.682 m³ / 84.957 m². Structural keel K at −2.66 gives **KB = 1.784 m**, BM = I/∇ = 1.350 m, KM = 3.134 m, or **yM = +0.474 m** in game space. Dry LCB z = +0.438 m, LCF ≈ +0.765 m. Signed coordinate conventions matter.

## A weight budget, not a measured lightship

Assume seawater 1.025 t/m³; stock mass = 116.68 × 1.025 = **119.597 t**. All transverse CGs lie on centreline; lockers represent symmetric port/starboard stow. Internal radii are RMS spread about each group's own centre, not extremes. These assumed weights were authored independently of stock roll frequency. No cargo is double-counted in the central cell.

| group | mass t | yCG | zCG | RMS x / local y (m) |
|---|---:|---:|---:|---:|
| Permanent iron ballast |50.000|−1.80|+.70|.55 / .17|
| Timber shell, deck, frames, floors and interior structure |43.000|−.19|+.54|1.65 / .96|
| Deckhouses, steering and fixed deck equipment |5.500|+1.73|+1.90|1.03 / .44|
| Rig: both masts, booms, cloth and running gear |3.000|+8.05|−2.00|.70 / 4.30|
| Ground tackle, chain and heavy fittings |5.000|+.20|−3.50|1.22 / 1.08|
| Secured stores, trim weights, pressed-full wing lockers |9.797|−1.05|+.08|1.55 / .43|
| Crew, service outfit, consumables |3.300|+2.12|+1.80|1.20 / .44|

The actual mast tips are y=18.82 and 21.92 m, above tapered lower/topmast sections, so high rig inertia matters. The fixed-ballast envelope at z [−4,+5.4], y [−2.10,−1.50] with 0.15 m lateral stand-off contains ~11.04 m³ *below* the hold. 50 t of iron at an assumed 7.4 t/m³ needs ~6.76 m³, leaving room for structure and fastening. This checks packing feasibility, not an iron-block or timber scantling survey. Reference yG = −0.5585, KG = 2.1015 m, zG = +0.4339 m (within 5 mm of measured upright zB). Static dry GM = 1.0326 m. Rigid roll inertia = Σ m[σx²+σy²+(yi−yG)²] = 644.1 t·m², k = 2.321 m.

Sensitivity: transfer ±4 t between bottom ballast and upper outfit and ±0.45 t between ballast and rig, keeping longitudinal first moment fixed. This deliberately tests plausible tuning uncertainty; the endpoints are not confidence intervals. KG spans 1.946–2.257 m, GM 0.877–1.188 m, I 582–701 t·m². At zero added inertia, T = 2πk/√(g GM) is 4.06–5.18 s, nominal 4.58 s. Positive fluid added inertia lengthens it (e.g. +20% of rigid inertia ⇒ 5.02 s nominal; an illustration, **not** an identified roll coefficient).

**Stock is quicker:** its dry frequency 1.94 rad/s gives T₀=3.24 s and the .54 damping ratio gives damped T=3.85 s. Infinitesimal release in the actual navigation code produces 3.916/3.865/3.852 s at 60/240/960 Hz. Matching the undamped 3.24 s with nominal GM would need k≈1.64 m, smaller than the modelled *rigid* radius: do not invent negative added inertia. The existing 84 righting regression cases pass; they check the cubic's own equilibrium, not its match to a hull.

Constant-volume, zero-trim integration of intact plating gives dry righting arms **0.0899 / 0.1779 / 0.3490 m** at 5 / 10 / 20°. Stock's dimensionless θ(1+1.45θ²), scaled to the same initial GM for comparison only, gives 0.0911 / 0.1882 / 0.4241 m. At 20° it is ~22% stiffer. Refining the sectional integration from 208×832 to 416×1664 changes these arms by <0.00004 m. Neither curve establishes downflooding, a loss-of-stability angle, or capsize.

## Damage calibration contract

The upper free-plane transverse I = ∫(2b)³ dz/12 = **57.3291 m⁴**; use interval Gauss quadrature exact for this cubic. Below the chine, reduce I by (V/18.55)^(3/2). The metacentric loss is I/∇loaded for equal inside and outside seawater density; if using a different density multiply by ρliquid/ρsea. Tabulated numbers below use conserved added water, the actual outer envelope to solve loaded upright waterline, and the nominal dry weight budget. “Fixed GM” treats the same water fixed at its upright CG. For a scalar gameplay comparison keep the external draft approximation explicit.

| water m³ | outer rise m (old V/A) | fixed GM m | free-surface loss m | corrected GM m |
|---:|---:|---:|---:|---:|
|1|.012 (.012)|1.044|.006|1.038|
|18.55|.214 (.218)|1.139|.424|.715|
|38|.434 (.447)|1.146|.371|.775|
|76|.855 (.895)|1.117|.298|.819|

The resulting zG−zB mismatch is <1.5 cm in these upright loaded fixtures; pitch equilibrium was not solved. More water **does not** imply less *total* righting moment at every fill. A little low water can initially act as ballast. Distinguish absolute restoring moment, corrected GM, and the difference relative to the same retained water fixed at its CG.

For a first isolated **damage-only** gameplay prototype: keep the stock dry torque, cubic and damping unchanged at V=0. Express the incremental moment of the moved liquid against a clearly named reference (e.g. ρg·116.68·1.0326; distinguish physical versus dimensionless torque). Do not call it absolute validation of the dry period. If using a fixed-to-free centroid correction at finite heel, do **not** also subtract the virtual-GM term. Choose and label whether exterior geometry, fixed-water ballast and added inertia are included versus intentionally held at baseline; check left/right symmetry, finite-angle equilibrium, positive tangent over the claimed range, volumes near empty/at the chine/at cap, equivalent sail load and timestep convergence. For a later absolute roll retune, change dry inertia, stiffness and sail/wave loading coherently in its own test. No dynamic slosh, impact loads, sinking, playable interior, hardware speed, or target OS behavior is claimed.

Principles: [US Navy Salvage Manual, Vol. I, ch. 4](https://www.navsea.navy.mil/Portals/103/Documents/SUPSALV/Salvage%20Docs/Salvage%20Manual%20Vol%201%20S0300-A6-MAN-010.pdf) (waterplane inertia, metacentre, fixed and free liquid). This is a source for hydrostatics only; no actual vessel dimensions or certified stability criteria were borrowed.

### Reproduce from the repository root

Use official Godot 4.7.2; Python 3 with NumPy ≥2.0 and SciPy (tested 2.3.5 / 1.17.0). The geometry tools are offline; the game never loads them. No Blender, model download, GPU or external asset is required.

```sh
D=tools/qa/hold_architecture
godot --headless --path . --script "$D/export_hold_shell.gd" -- /tmp/aurora-hold-tri.bin
python3 "$D/hold_sections.py" /tmp/aurora-hold-tri.bin tools/hull/loft.mjs
# Optional: append --svg /tmp/hold_sections.svg to redraw the measured diagram.
godot --headless --path . --script "$D/hold_dry_replay.gd"
godot --headless --path . --script res://tools/qa/loft_hydrostatics.gd
godot --headless --path . --script res://tools/qa/righting.gd
```
