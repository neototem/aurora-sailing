# A genuine inspection opening in Aurora's working deck

This schooner accessory is a plausible original design, not a surveyed historical hatch. It fits between the forward coachroof and mainmast, where the stock deck is unobstructed. No teleport, fake water decal, below-deck room, land, or new damage source. The packet is not a target-device visual or FPS certification.

* The offline Godot bake reads the original packed ArrayMesh. Two bays of six 172 mm deck strakes, x ±0.516, z +0.44415094 to +1.25547170, lose **24 deck triangles and 381 seam/fastener triangles**. It preserves every other triangle, the vertex/colour/UV/normal buffers and original surface order. Only the new 3.06 MB variant is referenced by the running ship; the golden original remains available to loft QA. No runtime boolean, second rendering of the complete hull, or new player collision bake.
* Six caulked boards, hidden backing tongue, transverse ledges, iron straps, bronze knuckles and pin, a recessed lifting eye and a fixed latch staple share a Blender model. The model has four exterior material surfaces in total. The 0.77 s open/close stroke is eased about a true hood pin at (−0.543,+1.764,+0.84981132). The starboard stance and fixed catch are usable without standing over the aperture. The interaction component must install the supplied keepout rect before enabling the player action.
* Lining, roof opening and continuous shaft are constructed from the [same authored V hold](../tools/qa/hold_architecture/hold_reference.json) as the volume solver. Timber above the roof ends at the real coaming. The forebay has a real 0.38 × 0.90 m transfer opening; the narrow V is not isolated behind a watertight visual wall. The dry/secured cover hides the complete lining. Shallow depth below the chine is not a flat puddle raised to the deck.
* While unsealed, the view-only water component reads the existing flooding state and true roll. Mesh updates cap at 15 Hz, dry and secure transitions are immediate, and unchanged simulation time produces no extra rebuilding. The simulation still runs at its normal rate; aperture state does not add litres or alter forces. An accepted voyage restore secures the hatch. Exact optional exterior-ocean masking is supplied by a separate component; no such shader exists in the original baseline. All four components should be promoted/tested together.

Godot 4.7.2, headless Linux, from the project root:

```sh
godot --headless --path . --script res://tools/qa/hold_inspection_model/geometry.gd
godot --headless --path . --script res://tools/qa/hold_inspection_model/flood_scene.gd
python3 tools/qa/native_build.py check --project .
```

Measured on the actual imported model: all 195 test rays are occluded closed. From eye (0.680,3.19,0.77) above starboard decking, 81 of 153 candidate downward rays see actual V lining; 9 reach the suction gutter. In the companion ocean-mask integration the real shader accepted a changing world→hull inverse, cleared on restore, and the V surface rebuilt 15 times in one moving second at 120 calls/s. A dark bilge is expected; these are ray and source checks, not a GPU image comparison.

Reproduce bakes: run `tools/qa/hold_inspection_model/bake_aperture.gd` with the same engine; `blender -b --factory-startup --python-exit-code 1 --python tools/blender/hold_inspection/hatch.py`. Optionally append `-- /tmp/aurora-hatch-study.png` for a CPU Cycles study of the geometry, not an in-game screenshot.
