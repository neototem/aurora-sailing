extends SceneTree
## Godot 4.7.2 --headless --path . --script res://tools/qa/hold_inspect_ocean_entry.gd -- --qa
## Real scene/material/uniform contract only. The dummy renderer does not draw pixels.
const ENABLE := &"hold_inspect_ocean_mask"
const FROM_WORLD := &"hold_inspect_world_to_ship"
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  push_error(message)

func _initialize() -> void:
 call_deferred("_run")

func _run() -> void:
 change_scene_to_file("res://main.tscn")
 await scene_changed
 var game := current_scene
 game.set_process(false)
 var mat: ShaderMaterial = game.water.plane.get_active_material(0)
 check(mat == game.water.mat, "Testing wrong material")
 var fields := {}
 for info in mat.shader.get_shader_uniform_list():
  fields[info.name] = info.type
 check(fields.get(ENABLE, -1) == TYPE_BOOL, "Enable uniform missing or shader parse failed")
 check(fields.get(FROM_WORLD, -1) == TYPE_PROJECTION, "Inverse pose mat4 missing or shader parse failed")
 # Dummy storage parses types, but returns null for shader default values.
 # Reject an enabled override; also check the actual production declaration.
 var initial = mat.get_shader_parameter(ENABLE)
 check((initial == null or initial == false) and mat.shader.code.contains("uniform bool hold_inspect_ocean_mask = false;"), "Mask must default off")
 var local := Vector3(-0.25, -0.8, 1.1)
 # Use production nav.pose(), including both signs of heel and pitch. Write the
 # same affine-inverse mat4 accepted from a Transform3D by ShaderMaterial.
 for i in 3:
  game.nav.pos = [Vector2(40.0,-16.0),Vector2(1007.0,-1012.0),Vector2(7.0,-12.0)][i]
  game.nav.heading = [-1.1, 2.53, 2.53][i]
  game.nav.attitude = Vector3(-0.65, [0.27,-0.36,-0.36][i], [-0.63,0.7,0.7][i])
  game.ship.transform = game.nav.pose()
  var world: Transform3D = game.ship.global_transform
  var inverse := world.affine_inverse()
  var pt := world * local
  mat.set_shader_parameter(FROM_WORLD, inverse)
  mat.set_shader_parameter(ENABLE, true)
  var actual: Transform3D = mat.get_shader_parameter(FROM_WORLD)
  check((actual*pt).distance_to(local)<0.00035,"Transform3D/mat4 upload, heading/heel/pitch/rebase boundary")
  check(mat.get_shader_parameter(ENABLE) == true, "Enable did not bind")
 mat.set_shader_parameter(ENABLE,false)
 check(mat.get_shader_parameter(ENABLE) == false, "Disable did not bind")
 print("HOLD INSPECT ocean real-entry: %d/%d (headless; no pixels)" % [checks-failures,checks])
 paused = false
 quit(1 if failures else 0)
