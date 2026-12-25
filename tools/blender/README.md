# Aurora: moving sheet blocks

![Blender studio render of the double block](sheet_block.jpg)

This is a replacement for the four large spherical tackle placeholders in `code/ship.gd` (two per mast), not additional static deck clutter. Both running tackles already carry four falls; the centre cheek separates the two grooved lignum-vitae wheels. The open iron suspension eye faces the boom on the upper block and the deck pad on the lower one. The slim cheeks have a longitudinal grain texture, eased rims, axle, bronze washers, six-sided pin heads and heel/strap fasteners. This is original, metre-scale artwork, with no copied meshes, textures or external dependencies.

## Mount

In `_mast()`, keep the existing `for j in 2:` loop and replace only its body:

```gdscript
rig.blocks.append(preload("res://art/kraken_sheet_block.gd").mount(self, j == 1))
```

Keep the existing two `mast.blocks[*].position` and `.quaternion` updates. The returned MeshInstance3D remains the original moving pivot. Do not change jib thimbles or multiply by the old sphere scale. No additional render layers, lights, collisions or per-frame work are needed.

## Rebuild and verify

```sh
blender -b --factory-startup --python tools/blender/sheet_block.py -- --out art/kraken_sheet_block.glb --preview /tmp/sheet_block.png
```

The GLB embeds all textures and uses one shared mesh, five PBR surfaces and 4,624 full-detail triangles. Blender 4.3.2 generated the GLB and the studio preview. A Godot 4.8 headless import and mount fixture checked both orientations, mesh sharing, five materials and a 0.159 × 0.2683 × 0.143 m AABB. The preview is a Blender close-up, not a screenshot of the Windows game.
