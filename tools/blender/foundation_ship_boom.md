# A working heel for each boom

The original tapered booms in `tools/hull/loft.mjs` run to the mast axis. Their
visible heels had no jaws, parrel or tack attachment. Each new one-metre group
uses a pair of scarfed oak cheeks, leather bearing strips, a tarred parrel with
nine turned trucks, two through-bolt heads per face and a forged tack bail. The
22 mm (diameter) tack lashing meets the moving bail and the sail tack in the
real rig. All geometry and the small longitudinal oak texture are original.
This is a designed fitting for Aurora, not a measured reconstruction.

```sh
blender --background --factory-startup -t 3 --python-exit-code 8 \
  --python tools/blender/foundation_ship_boom.py -- \
  art/foundation_ship_boom.glb tools/blender/foundation_ship_boom_study.jpg
```

The study is a **Blender Cycles CPU studio close-up**, not a Godot frame. It
shows the asset on representative spars. The asset exported to Godot contains
only the fittings, not the reference spars, backdrop or lights. The GPU/Windows
presentation still requires testing. At runtime the group follows the exact
baked boom and its topping lift, disappears beyond 28 metres and is not drawn
on Economy. No healthy sail dimensions, mast geometry or sail shader changed.

## Broken canvas and linkage

The damage state belongs to navigation. The ship reads its stage; it does not
roll independent failures. A leech gash grows into a connected blowout and then
loose luff strips. These are actual mesh boundaries (including shadow
silhouettes), not a decal or material fade. UVs stay in the intact cloth's
coordinate system, so the fabric and seams do not stretch across missing
panels. Each stage uses at most four cached, single-surface meshes of 34 by 44
quads; healthy uses the original 72 by 64. The named steering factor scales only
the visible blade once while wheel/helm demand stays independent. No new draw
calls or texture reads for damaged sails on any profile.

`tools/qa/foundation_ship.gd` exercises actual imported fittings and cloth:
stage transitions and reset, area loss, blade response, untouched healthy mesh,
no extra sail surfaces, Economy suppression, real mast bands and rig clearances
over 196 mast states. It is a headless geometry test, not a GPU frame rate.
