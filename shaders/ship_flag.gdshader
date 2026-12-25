shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float sim_time;
uniform float orientation;
uniform float strength;
uniform sampler2D fabric_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// The hoist remains on the sloping ensign staff. Longer, slower waves carry
// the body of the cloth; short gusts only excite the free fly edge.
vec3 fly(vec2 uv) {
    float u=uv.x, v=uv.y, gust=clamp(strength,0.,1.);
    float phase=sim_time*(4.7+2.*gust)+.23*sin(1.16*sim_time);
    float lag=.9*(v-.5)*u;
    float body=sin(7.8*u-phase+lag);
    float flick=sin(22.4*u-2.22*phase+2.3*v+.67*body);
    float envelope=u*(.38+.62*u);
    float swell=(.133+.11*gust)*body*u+.056*flick*envelope;
    vec2 run=vec2(sin(orientation),cos(orientation));
    vec2 crosswind=vec2(run.y,-run.x);
    float sag=(.37-.25*gust)*u*u;
    // Shorten the projected span as curvature rises, instead of stretching
    // the outer edge beyond the length of the cloth for each flutter.
    float projected=u*(1.65-.079*body*body);
    vec2 xz=run*projected+crosswind*swell;
    float twist=(v-.5)*.082*body*envelope;
    float crease=.019*sin(v*12.7+u*1.62-phase*.616)*u;
    return vec3(xz.x,4.09+v*1.036-sag+.49*swell+twist+crease,10.497+.348*v+xz.y);
}

void vertex() {
    vec3 p=fly(UV);
    vec3 a=fly(UV+vec2(.002,.0))-fly(UV-vec2(.002,.0));
    vec3 b=fly(UV+vec2(.0,.002))-fly(UV-vec2(.0,.002));
    NORMAL=normalize(cross(a,b));
    TANGENT=normalize(a);
    BINORMAL=normalize(cross(NORMAL,TANGENT));
    VERTEX=p;
}

void fragment() {
    // Reflective dyed bunting, not emissive paint: keep the Ukrainian
    // yellow and blue separated while allowing the sky and lamps to light it.
    float edge_aa=max(.001,fwidth(UV.y));
    vec3 dye=mix(vec3(.88,.55,.006),vec3(.005,.132,.60),smoothstep(.5-edge_aa*.47,.5+edge_aa*.47,UV.y));
    vec2 m=UV*vec2(1.65,1.036);
    vec2 edge=min(UV,1.-UV)*vec2(1.65,1.036);
    float border=min(edge.x,edge.y);
    float aa=max(.0002,fwidth(border)*.5);
    float hem=1.-smoothstep(.013-aa,.013+aa,border);
    float hoist=1.-smoothstep(.035,.046,m.x);
    // Yarn detail converges to a uniform mean before it goes subpixel.
    vec2 phase=m*vec2(315.,280.);
    vec2 visibility=1.-smoothstep(vec2(.17),vec2(.47),fwidth(phase));
    vec2 yarn=cos(TAU*phase)*visibility;
    float weave=.021*yarn.x+.016*yarn.y+.011*yarn.x*yarn.y;
    float join=1.-smoothstep(.002,.007+edge_aa,abs(UV.y-.5));
    float layers=clamp(.55*hem+.65*hoist+.24*join,0.,1.);
    ALBEDO=dye*(1.+weave)*(1.-.15*layers);
    NORMAL_MAP=texture(fabric_texture,UV*vec2(2.66,1.794)).rgb;
    NORMAL_MAP_DEPTH=.48;
    BACKLIGHT=dye*.25*(1.-.69*layers);
    ROUGHNESS=.79+.05*layers;
    SPECULAR=.19;
}
