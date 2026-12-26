# When the headsails blow out
A clew is the aft lower corner a sheet pulls on. Foundation's last torn-cloth
mesh correctly removes it, but the thimble and its sheets still followed the
old unattached mathematical corner through tacks and changes of hoist.

An exposed jib now leaves a real doubled, frayed piece of canvas, bronze
thimble and roped cringle on the two sheets when the existing damage model
declares complete sail failure. No second failure roll, change in drive or loss
of the existing stays/boom tackle. A stowed jib corner stays on its stay.
Practice repair returns the original rig. Every new asset is original.

## What actually moves

- One fixed-step 60 Hz rope with twelve constrained spans per pair of sheets.
  It is pinned to the two original rail fairleads; the corner carries more
  weight at the join. Hull-local gravity follows heel/pitch. Static or paused
  simulation time doesn't advance it; rebasing doesn't drag the gear. A clock
  jump is bounded to 0.20 seconds of presentation work, never a slow catch-up.
- A 10 cm foredeck contact field is baked offline from nine original triangle
  collider bodies (hull plus existing fittings). It includes actual camber,
  forecastle hatch, rail and windlass. At a heel a corner can settle on deck or
  hang **outside** the rail on its own sheets. This is a sampled top contact
  surface, not full 3-D rope, crew, self-collision, underwater drag, or cloth
  simulation. The little torn patch takes its pose from the release eye; the
  original torn sail mesh stays on the luff.
- Intact sailing incurs no per-frame rope solver and no new visible draw. On
  release only, each pair gets one instanced draw for twelve cord segments
  plus the small three-material Blender corner. No running cloth/mesh
  rebuilds, collision bodies, or per-frame node allocation. The same physical
  presentation is available on Economy.
- Blender asset: 848 source verts, 764 source faces, about 48 kB GLB; no
  textures/dependencies. Contact data: 19,602 byte cells, 3,601 supported,
  about 2.7 kB including its packed resource source.

## Reproduce

    blender -b -t 1 --factory-startup --python tools/blender/immersion_clew.py -- art/immersion_torn_clew.glb
    godot --headless --path . --import
    godot --headless --path . --script res://tools/qa/bake_immersion_foredeck.gd
    godot --headless --path . --script res://tools/qa/immersion_clew.gd -- --qa

Use Godot 4.7.2. Pass `-- --bake` only to regenerate the contact resource after
reviewing changes in the measured ship geometry.

18,061 checks pass. In the controlled original rig case, the three released
eyes fell 2.70, 3.04 and 4.36 m. One settled on the foredeck, two hung over the
side; all six loaded ends stayed on their fairleads. Poses matched at 30/60/120
Hz. Across six tack/heel stress cases, each **complete joined rope length**
deviated at most 0.7% (individual short segments briefly reached 7.2%).
In an actual 85-s over-canvassed gale course using normal game.drive/draw_world,
the wind damage released the three exposed corners at 66.73 s (5,100 fixed
steps). Pause, origin shift and explicit repair passed. The exact rigging,
ship, previous Foundation mesh and damage regressions remained green.

Validated geometry, linkage and simulation through the shipped game's scene
on the official Godot headless runtime, not native Vulkan/Metal pixels, target
hardware performance or a windowed player playtest.
