# Green water through the inspection hatch

The hull need not be broken to ship water. With the inspection-station pairing,
E (or B+A) moves the real hinged lid. A wave washing over the cap, across deck
and above the exposed coaming can now enter the same retained hold used by the
bilge pump, mass, draft, free-surface stability and visible hold water. A wet
deck texture, rain, a storm preset, or clicking the latch is not a water source.
Shutting the lid stops this path when its cover seats; it doesn't remove
water already shipped or stop a separate plank leak.

**Geometry and update.** Ship-local metres from the authored Blender ledges and
headers: x = ±0.4975, y = +1.772, clear fore/aft length = 0.778321 m. The
clear opening is 0.774429 m². The 0.342 m² opening in the *internal bow*
partition is not the deck hatch. Angle is 90° × smoothstep(0, 1, travel).
The linear 0.77 s stroke advances on the same 60 Hz clock as buoyancy, even
during multi-tick render frames. The hinge at x = −0.543, y = 1.764 and the
projected oak, backing and brace edges bound the unobstructed width. Using the
brace shadow along the entire length intentionally underestimates a partly
opened lid.

**Sampling.** Four equal-area cells over that exposed rectangle use
ocean.skin_height at the world coordinates of the tilted lip. For each fore/aft
row a transverse supply path must also overtop the authored cap and the deck
between the cap and opening at that row. The full CPU analytic wake is used
consistently, not the current renderer's optional GPU wake. No samples or helper
allocation while seated. When exposed, four cap samples and up to eight other
height samples per tick; no GPU readback.

**Flow and bookkeeping.** The admitted rate per row is the lesser of its
vented-orifice estimate (0.60 × horizontally projected cell area × √(2g head),
summed over wet cells) and the available overtopping supply across that row
(⅔ × 0.60 × wet edge length × √(2g) × head^1.5 per side). Head is vertical.
At severe heel/trim the internal V-hold water level uses a conservative
upper bound based on its upright volume and rotated extents: this may
underpredict intake rather than invent a positive pressure difference. Count
the seam exchange, then accepted hatch volume up to the stock 76 m³ ceiling,
then actual pump discharge. The readout is accepted hatch volume/step only;
neither structural integrity nor repair state changes because the hatch admitted
water. A consumed wave sample cannot be reused by a later tick.

**Limits.** This is a spatially sampled, quasi-steady model, not a deck-fluid,
air-compression, capsize or sinking simulator; all head estimates assume a
vented hold. It deliberately misses spray and running water arriving fore/aft
without continuous transverse wave contact. It doesn't add an external drain
through this aperture, plate damage, new weather or an FPS claim.

**Tests (official Godot 4.7.2, headless):**
- tools/qa/hatch_downflood.gd: independent area/rate bound, no intake from
  disconnected or spatially disjoint water, partial coverage, closed zero work,
  balance with a simultaneous seam, cap, pumping, 30/60/120 Hz delivery,
  60 s calm passage and actual FFT contacts before/after a 1 km origin shift.
- tools/qa/hatch_downflood_gale.gd: the real main scene's drive loop, opening
  from a clean intact boat, then 45 s of feature-test steering in a gale. First
  intake at 3.70 s with hull 1.0; 1.69661 m³ via hatch + 0.19334 m³ via seam
  = 1.88995 m³ retained. This is one deterministic simulated voyage, not a
  measurement of a historic vessel or a prediction for every storm.
- With the paired station implementation run tools/qa/hold_inspection_station.gd
  with -- --qa --require-hatch for the walked approach, actual key/gamepad
  interactions, pause/focus and accepted voyage restore.
