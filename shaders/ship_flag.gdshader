shader_type spatial;
render_mode cull_disabled;

uniform float sim_time;
uniform float orientation;
uniform float strength;
uniform sampler2D fabric_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

vec3 fly(vec2 uv){
    float u = uv.x, v = uv.y;
    float phase = sim_time*5.91+strength*.52*sin(3.12*sim_time);
    float twist = (v-.5)*sin(3.1*u-phase*.431);
    float slow = sin(9.83*u-phase+v*.89+.51*twist);
    float fast = sin(24.6*u-2.035*phase+v*1.42);
    float ripple = (.14*slow+.039*fast+.091*twist)*u;
    float reach = (1.63-.073*slow*slow-.033*abs(fast))*u;
    vec2 run = vec2(sin(orientation),cos(orientation));
    vec2 xz = run*reach+vec2(run.y,-run.x)*ripple;
    float drop = (.333-.228*strength)*u*u;
    float crease = sin(v*12.7+u*1.62-phase*.616);
    return vec3(xz.x,4.09+v*1.036+ripple*.58-drop+.021*crease*u,10.497+.348*v+xz.y);
}

void vertex(){
    vec3 p = fly(UV);
    vec3 a = fly(UV+vec2(.003,.0))-p;
    vec3 b = fly(UV+vec2(.0,.003))-p;
    NORMAL = normalize(cross(a,b));
    TANGENT = normalize(a);
    BINORMAL = normalize(cross(NORMAL,TANGENT));
    VERTEX = p;
}

void fragment(){
    float aa = max(.001,fwidth(UV.y));
    vec3 fabric = mix(vec3(.949,.566,.004),vec3(.004,.119,.613),smoothstep(.5-aa*.47,.5+aa*.47,UV.y));
    float edge = min(min(UV.x*1.56,1.56-UV.x*1.56),min(UV.y,1.-UV.y));
    float seam = (1.-smoothstep(.011,.02,edge))+.38*(1.-smoothstep(.002,.007,abs(UV.y-.5)));
    fabric *= 1.-.221*seam;
    ALBEDO = mix(vec3(.56,.449,.27),fabric,smoothstep(.011,.019,UV.x));
    NORMAL_MAP = texture(fabric_texture,UV*vec2(2.66,1.794)).rgb;
    NORMAL_MAP_DEPTH = .59;
    BACKLIGHT = fabric*(.26-.149*seam);
    ROUGHNESS = .769;
    EMISSION = fabric*.046;
}
