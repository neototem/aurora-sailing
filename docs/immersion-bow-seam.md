# A working bow seam: IMMERSION

When a wave drives the schooner's bow back into the water, the hull solver already measures the water's rise relative to that bow. A sound hull still ignores ordinary entries. As a joint works loose under excessive slams, later slams act on its diminished residual pressure capacity. A gradually rising crest only counts its *additional* load; the model remembers the capacity before the encounter until the bow has unloaded. A single long crest cannot cause a frame-rate-dependent runaway. This is an authored fatigue approximation, not a measured breaking load for historical timber.

If enough local support is lost, the forward seam opens and the existing vented hold exchanges water with the sea. This changes the mass and the draft through the existing navigation hooks. A hull retention of zero means the joint has fully opened, not that the whole ship has disintegrated. Neither spray nor a weather preset opens the planks by itself.

## Contact and pressure

The previous implementation admitted water through a damaged hull even when the local water lay below the breach. The replacement places one effective opening 0.70 m below the reference bow waterline. It compares *actual* water height at the bow with the water height inside, measured above the same opening. A trough can expose the opening completely. When the hold water stands higher, it flows back out; bilge water below the opening has no route to drain. No new exterior sample means no water exchange. A sealed hull exchanges nothing. Explicit pause-menu practice repair still restores the components and empties the hold; gradual player-operated pumps and on-deck repairs are not part of this change.

For a positive head difference, the magnitude is `Cd · area · sqrt(2g · |h_out − h_in|)`. Whichever side has the higher pressure supplies the flow. The constant-section compartment is filled to the lip with a free jet before inside pressure begins to rise. Above the lip the scalar pressure-head equation is integrated analytically over one fixed step, clipped at equilibrium and at the existing volume bounds. At constant external head, one long step or many small ones produce the same result. The trim/roll of liquid inside, transient water hammer, wet-area variation across the opening, multiple compartments, and sinking/capsize are not simulated.

The [US Bureau of Reclamation Water Measurement Manual, ch. 9 §1](https://www.usbr.gov/tsc/techreferences/mands/wmm/chap09_01.html) describes using a two-sided head for submerged openings and a one-sided head for free flow; [§5](https://www.usbr.gov/tsc/techreferences/mands/wmm/chap09_05.html) discusses discharge coefficients and geometry. These establish the model form, **not** ship-specific dimensions or accuracy. Maximum opening (0.125 m²), coefficient (0.62), effective plan area (53 m²), and bilge floor 0.35 m below lip are game parameters; the existing cap is 76 m³. The result is one effective seam/hold, not a pressure-vessel or finite-element simulation.

## Reproduce

```sh
godot --headless --audio-driver Dummy --path . --script res://tools/qa/immersion_bow_seam.gd -- --qa --economy
godot --headless --audio-driver Dummy --path . --script res://tools/qa/foundation_damage.gd -- --qa --integrated
```

The first run includes compared 6-minute voyages from the ordinary intact start using only the storm action, helm and hoist, plus a separate seeded-breach 60 s passage at 30 presentation ticks/s and the stock 60 Hz physics tick. The chamber tests include a dry hole, trapped bilge, inflow/outflow signs, fill cap, missing sample, equilibrium and exact fixed-head partition tests. Preliminary flooded state in the 60 s fixture isolates water exchange; it is not how the intact 6-minute test is started.

No new textures, displacement samples, nodes, physics bodies or audio resources. No changes in ocean, simulation loop, fauna, steering code, sky or time-of-day. These CPU scene runs do not establish graphical appearance or FPS on Mac/Windows.
