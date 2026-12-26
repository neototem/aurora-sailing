# At the bilge pump

Reef first. A sailor working the pump can remove water trapped below the lip of the damaged seam, and can sometimes keep ahead of a small leak. Pumping does **not** mend the hull or sails. If seawater is entering faster than the pump can discharge it, the hold keeps filling. There is no crew or automatic pump working while you steer.

## What is being modelled

An authored single-acting lift pump has a 100 mm bore and 240 mm piston travel: 1.885 litres swept per full cycle; 78% delivered after assumed valve and seal losses. The ship modelled here is not a survey of a particular surviving vessel. These are simulation assumptions, not historical measurements or equipment advice. For an order-of-magnitude modern comparison, the [Whale Gusher 10 Mk3 manufacturer's performance table](https://whale.navico.com/globalassets/whale/marine/bilge/bilge-resources/gusher_10_installation_guide.pdf) gives 41 and 65 L/min at 45 and 70 strokes/min respectively. It is a different pump design.

The 38 W mechanical effort budget, 9 J friction per cycle, and 70% effective mechanical-to-hydraulic work conversion limit cadence against the actual inferred lift (2.85 m spout height above bilge floor, less the interior water level). The maximum is 39 cycles/min. In metre, kilogram and second units, each loaded cycle costs `9 + density * gravity * lift * delivered_volume / 0.70` joules. Shallower water means more lift, not a constant rated flow at every depth. Dry operation moves the lever with no water discharge. Priming time, water slosh in a separate pump well, fatigue, hose transients and individual mechanical valve dynamics are not simulated.

## Integration

- Only an operator at the actual deck pump sets `damage.pump_active`. Clearing the flag immediately clears discharge telemetry and freezes the handle. Explicit practice repair resets phase, state and flooding.
- `damage.pump_phase` is normalized cycles in [0,1). At 0 the plunger is high; it descends to its bottom at 0.5, then discharges on its return to 1. Integrating positive plunger travel makes complete and partial strokes consistent across wraps. No time passes when the game is paused.
- `last_pump_flow_m3s` is the **nonnegative** volume actually removed divided by the last positive step duration. `last_breach_flow_m3s` remains the independent **signed** exchange through the seam. Their difference changes the water volume, and the existing draft and mass response receives that change normally. Idle pump operation does not recalculate flood, and pumping cannot remove more than the water in the hold.

## Reproduce

After Godot 4.7.2 import, run:

    godot --headless --audio-driver Dummy --script res://tools/qa/seamanship_pump.gd -- --qa --economy

In 60 simulated seconds the automated tests remove 48.52 L from a sealed shallow bilge initially holding 200 L, versus 57.34 L at a full hold. At a static wetted head of 0.80 m a minor opening (hull retention 0.63) takes in 17.44 L while the pump removes 48.50 L. With the same exterior head and a fully open seam, 18.42 cubic metres enter against just 51.16 L pumped: the operator loses. These last two controlled hydraulic fixtures are not claims about a specific playthrough. Tests also cover a dry barrel, part stroke, near-empty clamp, operator departure, pause/reset, volume conservation, existing production fixed-step plumbing and 30/120 Hz agreement. Gameplay integration and the visible animated lever are tested separately.
