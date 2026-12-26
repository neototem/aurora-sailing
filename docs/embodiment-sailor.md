# Feet on Aurora's deck

Look down from the wheel, bow or a free deck watch. The sailor wears original cuffed serge trousers, welted leather boots and a short buttoned work jacket. These are ordinary depth-tested 3D surfaces below the eyes, not screen-space feet. There is deliberately no floating hand pair pretending to grip the wheel or pump. This is a first-person lower-body proxy, not an exterior crew character or a full humanoid.

**Contact.** The accepted walker distance and alternating footfall serial already used by the soundscape select the support foot; it remains anchored in ship-local metres while the other foot advances. Soles follow local camber and sheer, so rolling or rebasing the whole schooner does not break contact. A two-link inverse-kinematic solve flexes each knee; eyes under a low boom lower the hips, and a squeezed stance folds the jacket. Turning your eyes alone does not start a gait loop. The clothing never changes the camera, controls, pump, collision grid, sound events or ship dynamics.

**Budget.** One original skinned mesh, seven joints, three material surfaces and 6,552 triangles, no image textures or secondary shadow/reflection draw. Stock exterior view does not load the asset. The proxy hides above its useful downward viewing angle and on all external views; first-person lights and scene depth remain native. The pose solver constrains foot centres against the existing walkable region, not a second full-body collision simulation.

**Rebuild and verify.** Generate the GLB with Blender 4.3:
```sh
blender -b -P tools/blender/embodiment_sailor.py -- "$PWD/art/embodiment_sailor.glb"
godot --headless --path . --import
godot --headless --path . --script res://tools/qa/embodiment_deck_body.gd -- --qa
```
The generator takes an optional second path for a Blender Cycles CPU model study. The QA walks through the real game input route, tests look-down projection and contact, hiding and rebase, and samples 495 poses on the fitted ship, including narrow passages and ducking under the boom. A Blender study is not a Godot rendered frame. Real Mac/Windows graphics, frame pacing and comfort still need a device playtest.
