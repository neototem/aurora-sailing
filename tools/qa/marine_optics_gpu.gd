extends SceneTree
## GPU contract test. Run with a graphical RenderingDevice (not --headless):
## godot --path . --rendering-method forward_plus --audio-driver Dummy \
##     --script res://tools/qa/marine_optics_gpu.gd -- --qa
const CASES := [
    "Snell: overhead and grazing travel", "Beer: clear water orders R<G<B",
    "depth decreases contrast in every channel", "particles decrease contrast",
    "low sun and overcast reduce contrast", "actual exit length matters",
    "opaque reflection pipeline owns the interface", "surface parcels vary",
    "storm and wake increase loading", "body is unchanged outside near field",
    "surface lighting and entrainment change body", "particulate is bounded",
    "float-origin shift preserves loading", "10 km wrap preserves loading",
    "moonlight suppresses day atlas", "night veil respects unlit water",
    "day compatibility is exact"
]
const PROBE := """
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/ultimate_water_optics.gdshaderinc"
void fragment() {
    int i = int(min(floor(UV.x*17.0), 16.0));
    vec3 a = aurora_submerged_contrast(1.2,1.5,0.8,0.0,0.12);
    vec3 body = vec3(0.002,0.045,0.072);
    float p = aurora_suspended_matter(vec2(0.0,0.0),0.0,0.0);
    float q = aurora_suspended_matter(vec2(-10.0,50.0),0.0,0.0);
    vec3 b = aurora_water_body(body,0.75,0.62,0.8,0.0,p,1.0);
    bool ok = false;
    if (i==0) { ok = abs(aurora_cos_water(1.0)-1.0)<0.0001 && abs(aurora_cos_water(0.0)-0.6651)<0.003; }
    if (i==1) { ok = a.r>0.0 && a.r<a.g && a.g<a.b && a.b<1.0; }
    if (i==2) { ok = all(lessThan(aurora_submerged_contrast(4.0,4.3,0.8,0.0,0.12),a)); }
    if (i==3) { ok = all(lessThan(aurora_submerged_contrast(1.2,1.5,0.8,0.0,0.7),a)); }
    if (i==4) { ok = all(lessThan(aurora_submerged_contrast(1.2,1.5,0.08,0.0,0.12),a)) &&
                     all(lessThan(aurora_submerged_contrast(1.2,1.5,0.8,1.0,0.12),a)); }
    if (i==5) { ok = all(lessThan(aurora_submerged_contrast(1.2,3.9,0.8,0.0,0.12),a)); }
    if (i==6) { ok = all(lessThan(abs(aurora_submerged_contrast(0.0,0.0,1.0,0.0,0.5)-vec3(1.0)),vec3(0.0001))); }
    if (i==7) { ok = abs(p-q)>0.04; }
    if (i==8) { ok = aurora_suspended_matter(vec2(0.0),1.0,0.0)>p+0.25 && aurora_suspended_matter(vec2(0.0),0.0,1.0)>p+0.35; }
    if (i==9) { ok = all(equal(body,aurora_water_body(body,0.05,0.0,0.2,1.0,0.9,0.0))); }
    if (i==10) { ok = distance(b,aurora_water_body(body,0.75,0.62,0.08,0.0,p,1.0))>0.006 &&
                      distance(b,aurora_water_body(body,0.75,0.62,0.8,0.0,0.8,1.0))>0.013; }
    if (i==11) { ok = p==aurora_suspended_matter(vec2(0.0),-1.0,-1.0) &&
                      aurora_suspended_matter(vec2(0.0),3.0,4000.0)<=1.0; }
    vec2 local=vec2(122.5,-301.0);
    float pre=aurora_suspended_matter_rebased(local,vec2(9000.0,0.0),0.53,0.28);
    if (i==12) { ok = abs(pre-aurora_suspended_matter_rebased(local+vec2(1000.0,-1000.0),vec2(8000.0,1000.0),0.53,0.28))<0.00015; }
    if (i==13) { ok = abs(pre-aurora_suspended_matter_rebased(local-vec2(1000.0,0.0),vec2(0.0),0.53,0.28))<0.00015; }
    if (i==14) { ok = all(lessThan(aurora_submerged_contrast_lit(1.2,1.5,0.8,0.0,0.12,1.0),a*0.045)); }
    if (i==15) { vec3 dark_day=aurora_water_body_lit(vec3(0.0),0.6,0.7,0.63,0.45,0.39,1.0,0.0);
                 vec3 dark_night=aurora_water_body_lit(vec3(0.0),0.6,0.7,0.63,0.45,0.39,1.0,1.0);
                 ok=all(lessThan(dark_night,dark_day*0.085)) && all(greaterThan(dark_night,vec3(0.0))); }
    if (i==16) { ok=all(equal(b,aurora_water_body_lit(body,0.75,0.62,0.8,0.0,p,1.0,0.0))) &&
                     all(equal(a,aurora_submerged_contrast_lit(1.2,1.5,0.8,0.0,0.12,0.0))); }
    COLOR=ok ? vec4(0.0,1.0,0.0,1.0) : vec4(1.0,0.0,0.0,1.0);
}
"""
func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var vp := SubViewport.new()
    vp.size = Vector2i(170, 12)
    vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(vp)
    var bar := ColorRect.new()
    bar.size = Vector2(vp.size)
    var mat := ShaderMaterial.new()
    var shader := Shader.new()
    shader.code = PROBE
    mat.shader = shader
    bar.material = mat
    vp.add_child(bar)
    await process_frame
    await RenderingServer.frame_post_draw
    await process_frame
    await RenderingServer.frame_post_draw
    var img := vp.get_texture().get_image()
    if img == null or img.is_empty():
        push_error("No GPU readback; render the test with a supported graphics driver.")
        quit(2)
        return
    var failures := 0
    for i in CASES.size():
        var col := img.get_pixel(i*10+5, 6)
        if col.g<0.90 or col.r>0.10 or col.b>0.10:
            failures += 1
            push_error("OPTICS FAIL: "+CASES[i]+" "+str(col))
    print("Optics GPU contracts: %d/%d" % [CASES.size()-failures, CASES.size()])
    quit(1 if failures else 0)
