shader_type spatial;
render_mode cull_disabled;

uniform float sim_time;
uniform float orientation;
uniform float strength;

vec3 fly(vec2 uv){
    float u=uv.x,v=uv.y;
    float phase=sim_time*5.91+strength*.44*sin(3.12*sim_time);
    float ripple=sin(9.83*u-phase+v*.89)*.136+sin(27.6*u-2.035*phase+v*1.42)*.042;
    float l=(1.668-.109*abs(ripple))*u;
    vec2 run=vec2(sin(orientation),cos(orientation));
    vec2 xz=run*l+vec2(run.y,-run.x)*ripple*u;
    float drop=(.234-.138*strength)*u;
    return vec3(xz.x,4.09+v*1.036+u*ripple*.691-drop,10.497+.348*v+xz.y);
}
void vertex(){
    vec3 p=fly(UV);
    vec3 a=fly(UV+vec2(.003,.0))-p;
    vec3 b=fly(UV+vec2(.0,.003))-p;
    NORMAL=normalize(cross(a,b));
    VERTEX=p;
}
void fragment(){
    vec3 fabric=mix(vec3(1.,.61,.003),vec3(.003,.149,.78),step(.5,UV.y));
    float edge=min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
    ALBEDO=fabric*mix(.75,1.,smoothstep(.009,.016,edge));
    BACKLIGHT=fabric*.291;
    ROUGHNESS=.756;
    EMISSION=fabric*.065;
}
