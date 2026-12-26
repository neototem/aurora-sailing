# North Atlantic humpback

The model measures 14.394 m from rostrum to fluke tips. Open `Humpback.blend`
to edit the seven painted anatomical parts. The single mesh in
`art/fauna/whale.glb` contains 50,300 vertices and 99,788 triangles before
Godot builds its levels of detail. No external textures are required.

## Regeneration

From the project root, run

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/whale/humpback.py
```

The generator rewrites both the Blender source and the GLB. Keep a separate
copy of manual edits. In Blender the animal faces +Y. The glTF conversion
maps that to -Z in Godot. The `Pigment` colour attribute holds linear skin
colours. The first UV coordinate blends the pectoral fins from the attached
shoulder into the articulated blade. The second distinguishes eyes, shell
clusters, skin and other surfaces after export.

## Playback

Call `setup(water)` after adding the whale node to the game. A rising edge
on `set_encounter(true, seed_value)` starts one pass. Hold it for 34 seconds.
A falling edge starts a submerged departure. An animal already in the air
finishes its arc before leaving. A new encounter waits for the previous
one to finish. Simulation time, the 16 spinal frames and both spray systems
freeze at a zero time step. Use `translate_domain(shift)` when the ship
and water rebase.

Normal passes breathe around 3 and 10 seconds. A seed divisible by five
selects a single rolling breach, with take-off near 4 seconds and impact
near 6 seconds. A fluking dive follows around 15–19 seconds. Waves, steering
and collision avoidance can change the timing or cut a pass short. Follow
`surface_event` for the actual position, velocity and size of each breath,
landing or tail impact. The host supplies ocean foam and sound. The whale
renders its own breath and dripping wake.

## Regression check

Run after importing the project in Godot 4.7.2.

```sh
godot --headless --path . --script res://tools/whale/test_encounters.gd
```

This exercises 37 deterministic passes on analytic waves, including
mid-pass cancellation, fast turns, different frame rates, a pause and
kilometre-scale origin shifts. The process exits with status 1 on failure.
