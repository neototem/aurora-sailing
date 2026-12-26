# Port-bow collision apron

![Dry CPU model study: lowering and seated](../tools/blender/damagecontrol_apron_study.jpg)

This is a dry Blender geometry study, not an in-game screenshot. It shows the original four-surface apron against the actual extracted ship meshes. The game uses the sail plan's existing linen textures. The temporarily deployed pad does not replace the shell, close its split or repair structural damage.

At the port foredeck working station the player tends the head and hauling lines. The forward end lowers gathered **aft of the stowed anchor**, then spreads under the flukes. Two head pennants run to the port rail and bitt, while forward and aft downhauls pass round the moulded hull and keel to starboard. A heavier bound foot and sewn gore boundaries make the geometry readable. The first 65% lowers the package; the last 35% seats the cloth across the port representation of the breach. As the damage model loses coverage, the renderer reverses the guided poses; it does not simulate a free-floating torn mat. A single player is a simplification of a rigged crew operation, not a literal reenactment, repair specification or full cloth solver.

The 2.42 m fore-aft apron is cut to the bow's rising forefoot. Ten normalized shape keys on one mesh drive both the fitted canvas and hanging lines; only adjacent poses are blended. Nothing is loaded before first use. Four surfaces / 4,048 triangles at full detail. No postprocess, new textures or water-renderer changes. The UI standing and prompt anchors are ship-local. Neither placement nor mesh geometry controls the hydraulic area.

## Reproduce

In the project directory, export the original collision/fit reference and bake the Godot-importable GLB with Blender. The optional geometry audit sweeps 101 intermediate states, checking the complete reconstructed skin and ropes against a BVH from the actual bow mesh. Intentional contact at the four belays is excluded. Add `--study` for dry Blender reference renders.

```sh
godot --headless --script res://tools/hull/export_mat_shell.gd -- /tmp/bow.f32
blender -b --factory-startup --python tools/blender/damagecontrol_mat.py -- /tmp/bow.f32 art/damagecontrol_mat.glb --audit
godot --headless --editor --import
godot --headless --script res://tools/qa/damagecontrol_apron.gd -- --qa --economy
```

The fixture drives the imported mesh in the real ship scene through 80 poses; it checks skin separation including triangle interiors, rope edge intersections, seated area bounds, actual hydraulic shell aperture independence, reverse haul and reset. It does not certify appearance or GPU frame time on a physical Mac or Windows PC.
