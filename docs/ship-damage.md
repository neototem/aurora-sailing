# Aurora: load-driven damage (Foundation candidate)

The weather selector never subtracts hit points. Actual sail loading, helm loading and bow re-entry are sampled from the sailing solver. A vessel can be disabled: remaining sail drive reaches zero on a run seam; a failed stock ceases transmitting helm orders; an open breach admits water, adds inertial mass and consumes freeboard. Damage remains when the skipper pauses, recentres the world, or selects another preset. Use an explicit refit/reset to repair; ordinary spray and a wet deck are not hull flooding.

## What is measured and what is assumed

- **Canvas/rig assembly, not each spar.** Equivalent pressure on the original plan is ½ρair Vappar² times exposed area fraction, a bounded incidence/fill proxy, and heel projection. Above a 165 Pa game proof-load the seam accumulates overstress. Slacken or reef and load falls; force is resolved on the remaining effective area. Separating the atmospheric wind from vessel and mast motion matters here. [NASA Glenn: the lift equation](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/lift-equation/) supports the force scaling, **not** these rig strength values.
- **Steering stock.** The through-water speed and actual helm deflection determine an equivalent transverse pressure. The 12.5 kPa proof-load decreases as the stock cracks; reduced blade travel also relieves load. A centred rudder is not damaged just because the rig fails. The model does not resolve rudder flutter, individual hinges or propeller wash.
- **Hull.** Sample wet forward re-entry relative to the moving bow, not the weather ID or a previously decaying impact effect. Only an energetic, wet slam above 5.8 m/s at sufficient forward speed accumulates local damage. An increasing crest contributes only its additional peak, and must unload before another full event counts. A synthetic square crest at 30/60/120 Hz gives the same hull retention.
- **Breach and retained water.** When hull strength drops below .65, the breach opens. A quasi-steady orifice approximation with a decreasing head admits water into one vented compartment of up to 76 m³. The added mass factor uses the loft's 116.68 m³ design displacement; draft change uses its 84.96 m² waterplane. A completely flooded compartment adds about 0.895 m immersion before further volume/heel effects. This is a bounded damaged-compartment model, not multi-compartment flooding, a capsize simulator, universal foundering or a naval-engineering certificate. The [UK Maritime & Coastguard Agency's stability guide](https://assets.publishing.service.gov.uk/media/6697d3ba0808eaf43b50d15f/197-070_MCA_Stability_PV.pdf) explains reduced freeboard and further ingress; free-surface/slosh is not simulated here.
- All proof-loads, exposure rates, stock travel, breach area and compartment capacity are authored gameplay assumptions. They are not certified strength measurements of a particular historical vessel. Full destruction in seconds is not guaranteed just by selecting a storm: luffing, reefing or losing speed can arrest damage without magically repairing it.

## Integration contracts

The stand-alone runner covers the component without depending on the other Foundation branches.
The integrated runner expects the actual navigation/main hooks:

1. Navigation owns one `preload("res://code/ship_damage.gd").new()` per vessel. Before resolving sail pressure, call `damage.sample_rig(exposed,apparent_speed,incidence,_cloth_load,attitude.z)`. Apply `drive_factor()` to sail pressure only, not bare-pole windage.
2. In the nine-probe buoyancy step, call `damage.sample_entry(entering,wet,immersion)`. Add `draft_offset()` to the **target heave**; keep observed wave heights and velocities unchanged. Apply `mass_factor()` to surge/sway acceleration and `steering_factor()` to blade authority and rudder drag.
3. Exactly once per positive fixed tick, immediately after buoyancy, call `nav.damage.step(nav,FIXED)`. Never advance damage on HUD redraws, paused frames or floating-origin shifts. `stage(retained)` and `worst_stage()` expose sound/strained/damaged/failed (0–3); raw fields `sail`, `rudder`, `hull`, `flood` are in [0,1]. An explicit practice refit can call `reset()`.
4. Any visible tears, rudder mesh changes and helm messaging belong to the ship/HUD integration; this low-spec CPU model adds no nodes, textures, shaders, physics bodies, broadphase queries or RNG. No allocations per physics tick.

## Reproduce (official Godot 4.7.2)

```sh
godot --headless --audio-driver Dummy --path . --script res://tools/qa/foundation_damage.gd -- --qa
godot --headless --audio-driver Dummy --path . --script res://tools/qa/foundation_damage.gd -- --qa --integrated
```

The second run actually instantiates `main.tscn`, sails through its baked ocean, runs the 60 Hz helm/rig/buoyancy loop and checks repeated voyages, pause, origin rebasing and weather changes. It also compares sound/broken drive and steerage, a flooded compartment's displacement, a full-cloth course held in a gale and a reefed passage. Headless evidence asserts simulation and scene integration, not rendered tear quality or weak-PC GPU performance.
