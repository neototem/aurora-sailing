shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float school_clock;
// x holds tail phase; y sets individual tail-beat rate. No shader TIME:
// pausing the ship also pauses the last, complete atlas.
varying float flank_flash;
void vertex(){
 float tail=pow(smoothstep(-.12,.51,VERTEX.z),1.38);
 float phi=school_clock*(9.2+4.6*INSTANCE_CUSTOM.y)+6.283185*INSTANCE_CUSTOM.x;
 VERTEX.x+=.075*tail*sin(phi-3.3*VERTEX.z);
 // Simulate the silver flank's response to coherent banking, not random sparkle.
 vec3 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 flank_flash=.75+.70*pow(max(0.,dot(wn,normalize(vec3(-.61,.70,.35)))),5.);
}
void fragment(){
 ALBEDO=COLOR.rgb*flank_flash;
}
