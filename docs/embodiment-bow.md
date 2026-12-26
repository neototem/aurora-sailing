# A sprung seam in the port bow

![Dry exterior mesh comparison, before and after opening](../tools/blender/embodiment_bow_study.jpg)

This is a Blender CPU study of the two actual exterior meshes under the same dry studio lighting, not a native Godot screenshot. The gap is below the design waterline. It is most legible as the sea exposes the bow; it is not enlarged or illuminated to make it visible through seawater.

## Placement and hydraulic driver

Navigation samples a bow entry station 8.63 m forward of origin, and the damage model puts the nominal seam 0.70 m below the waterline. Flow is an aggregate single opening, not a side-by-side hull stress solution. The renderer represents it with **one port-side carvel seam**, not a duplicate breach on both sides. A 2.10 m tapered run follows the shell curvature and slight plank rise. The sampled broken timber lips are 42 mm thick. These dimensions and side choice are game art assumptions, not scantlings from a shipyard survey.

Only the existing `breach_area_m2()` drives separation. Mild hull wear and a full bilge alone cannot open the shell. As residual strength drops below 0.65 the relative morph weight follows the hydraulic area divided by 0.125 m². The lower lip springs inboard, the upper one shifts less. At maximum, vertical separation peaks at 90.8 mm and maximum 3D vertex displacement is 77.75 mm. The seam reaches zero width at both ends. Its projected lateral opening matches the hydraulic area; this is **not** an exact hydrodynamic coupling to every distorted triangle.

## Geometry and cost

The offline baker clips the original 1,104 triangles of the red lower-shell finish against the seam stations and its local deformation band. It interpolates the exact positions, UVs and painted colors from the finished `ship.res`, splits the inner edges, and adds endgrain reveal faces. The 72,174-byte resource has 1,496 outer triangles and 116 reveal triangles with one normalized blend shape containing absolute target positions and unit normals. This is an actual opening in the replacement mesh, with no black decal or opaque surface beneath it.

Before a leak, the original ship draws exactly as before; the alternate mesh is not loaded or instantiated. At first opening, an instance-only material collapses the original lower shell's submitted triangles before rasterization. The other nine surfaces, hydrostatics, deck collisions, pump and rig keep their original resources. The active replacement adds two surfaces, not a second copy of the whole vessel. A repair restores the exact previous bottom material and hides the cached alternate. Economy and High use the same opening; the shader lighting and native performance need hardware validation.

## Reproduce

Rebake only when the finished source hull changes:

```sh
godot --headless --script res://tools/hull/bake_bow_seam.gd
godot --headless --script res://tools/qa/embodiment_bow_shell.gd -- --qa --economy
```

The test intersects planes with the **actual deformed asset triangles**, including reveal geometry. At four representative levels it measured 0.00073948, 0.01183496, 0.04733982 and 0.12500666 m² of opening against solver targets of 0.00073964, 0.01183432, 0.04733728 and 0.125 m². Every triangle outside the bend retains its original packed normal, and every deformed triangle has a target normal aligned with its new surface. It checks lazy initialization, both material tiers, untouched surroundings and the actual repair action. In the standard over-canvassed gale passage the new shell first appeared at simulated second 33, matching the hydraulic aperture. No total breakup, new collision response, or measured hardware frame rate is claimed.
