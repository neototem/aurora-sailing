extends SceneTree
## Run from an unmodified supported Aurora water shader + optics include.
## Set AURORA_OPTICS_OUTPUT to an existing writable directory.
## The baselines and variants are rendered by the SAME process, camera,
## material, and frozen simulation. Only a QA uniform is toggled.
const INCLUDE_LINE := '#include "res://shaders/atmosphere.gdshaderinc"'
const HOOK_VERTEX := "wpos=position;"
const HOOK_BODY := "ocean*=mix(vec3(1.),vec3(.63,.667,.763),storm);"
var game
var out_dir := ""
func _initialize() -> void:
    call_deferred("_run")
func _fail(msg: String) -> void:
    push_error(msg)
    quit(2)
func _run() -> void:
    out_dir=OS.get_environment("AURORA_OPTICS_OUTPUT")
    if not DirAccess.dir_exists_absolute(out_dir):
        _fail("Supply an existing AURORA_OPTICS_OUTPUT directory.")
        return
    change_scene_to_file("res://main.tscn")
    await scene_changed
    game=current_scene
    game.set_process(false)
    game.hidden=true
    game.instruments()
    var shader: Shader=game.water.mat.shader
    var src: String=shader.code
    if src.contains("aurora_water_body(") or src.contains("aurora_water_body_lit("):
        _fail("Baseline already integrates optics; run against the pre-hook ocean or adapt comparison explicitly.")
        return
    var night_hook:="ocean*=mix(vec3(1.),vec3(.108,.154,.224),night);"
    var has_night:=src.count(night_hook)==1
    var body_anchor:=night_hook if has_night else HOOK_BODY
    var extra_uniforms:=""
    var load_expr:="aurora_suspended_matter(position.xz,max(storm,0.65*smoothstep(0.274,2.34,intensity.x)),max(froth.x,0.35*froth.y))"
    if src.contains("varying vec4 wash;"):
        var domain:="detail_origin" if src.contains("uniform vec2 detail_origin") else "qa_domain"
        if domain=="qa_domain": extra_uniforms="\nuniform vec2 qa_domain=vec2(0.0);"
        load_expr="aurora_suspended_matter_rebased(position.xz,"+domain+",max(storm,0.65*smoothstep(0.274,2.34,intensity.x)),max(wash.w,max(froth.x,0.35*froth.y)))"
    var scatter_expr:="aurora_water_body_lit(ocean,NoV,NoL,to_sun.y,storm,marine_load,medium,"+("night" if has_night else "0.0")+")"
    for anchor in [INCLUDE_LINE,HOOK_VERTEX,body_anchor]:
        if src.count(anchor)!=1:
            _fail("Unsupported water shader: absent or ambiguous anchor: "+anchor)
            return
    shader.code=src.replace(INCLUDE_LINE, INCLUDE_LINE+'\n#include "res://shaders/ultimate_water_optics.gdshaderinc"\nvarying float marine_load;\nuniform bool qa_optics;'+extra_uniforms).replace(HOOK_VERTEX, 'marine_load='+load_expr+';\n '+HOOK_VERTEX).replace(body_anchor, body_anchor+'\n if(qa_optics){ ocean='+scatter_expr+'; }')
    game.light_mode=1
    game.nav.select_weather(0,true)
    game.camera.choose(1)
    # A legal bow-camera drag outboard/down. Horizon band, hull and water
    # remain in frame rather than replacing the game's camera with a test rig.
    game.camera.orbit=1.05
    game.camera.tilt=-0.21
    for i in 90: game.drive(1.0/60.0,0.0,0.0)
    await _pair("calm-day")
    game.nav.select_weather(2,true)
    game.light_mode=2
    for i in 90: game.drive(1.0/60.0,0.0,0.0)
    game.sky.storm_light(game.nav.time,game.nav.storm,0.0,0.0)
    await _pair("squall")
    if has_night:
        game.light_mode=3
        game.nav.select_weather(1,true)
        for i in 60: game.drive(1.0/60.0,0.0,0.0)
        await _pair("moonlit")
    for player in game.sound.voices.values(): player.stop()
    game.queue_free()
    for i in 6: await process_frame
    quit()
func _pair(tag: String) -> void:
    var t: float=game.nav.time
    var cam: Transform3D=game.camera.global_transform
    print("OPTICS FRAME ",tag," sea=",game.nav.sea," cloud=",game.nav.storm," sun=",game.water.mat.get_shader_parameter("to_sun")," t=",t," camera=",cam)
    for opt in [false,true]:
        game.water.mat.set_shader_parameter("qa_optics",opt)
        for i in 4:
            await process_frame
            await RenderingServer.frame_post_draw
        assert(game.camera.global_transform==cam and game.nav.time==t)
        var img:=root.get_texture().get_image()
        assert(not img.is_empty())
        var path:=out_dir.path_join(tag+("-optics" if opt else "-baseline")+".png")
        assert(img.save_png(path)==OK)
        print("OPTICS CAPTURE ",path," ",img.get_size())
