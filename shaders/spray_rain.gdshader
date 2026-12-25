shader_type spatial;

render_mode skip_vertex_transform, unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform float night=0.;

uniform float clock;
uniform float storm;
uniform vec3 drift;
uniform vec3 wind;
varying flat float strength;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 volume = vec3(44.0,30.0,44.0);
	float fall = mix(13.0,19.0,seed.w);
	vec3 velocity = vec3(wind.x*0.5,-fall,wind.z*0.5);
	vec3 free_fall = drift + vec3(0.0,-clock*fall,0.0);
	// Wrap in world space so turning the camera doesn't drag the rain with it.
	vec3 delta = mod(seed.xyz*volume+free_fall-eye,volume) - 0.5*volume;
	vec3 world = eye+delta;
	vec3 v = (VIEW_MATRIX*vec4(world,1.0)).xyz;
	vec3 tangent = (VIEW_MATRIX*vec4(velocity,0.0)).xyz;
	float dist = length(delta);
	float units = max(0.00001,-v.z*2.0/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y));
	// A two-pixel reconstruction footprint keeps distant streaks continuous
	// through MSAA. Scale their transmission by distance to avoid thick lines.
	float width = max(0.003,2.05*units);
	vec2 axis = normalize(tangent.xy + vec2(0.0001));
	strength = smoothstep(0.16,0.98,storm)*smoothstep(0.94,3.3,dist);
	strength *= (1.0-smoothstep(11.0,21.0,dist)) * (1.0-smoothstep(10.0,14.9,abs(delta.y)));
	strength *= (0.043+0.081*seed.w)*min(1.0,0.0067/width);
	strength *= smoothstep(0.3,1.8,-v.z)*smoothstep(-0.5,0.4,world.y);
	if(strength < 0.0009){ width=0.0; tangent=vec3(0.0); }
	v += tangent*(UV.y-0.5)*(0.009+seed.w*0.007);
	v.xy += vec2(axis.y,-axis.x)*(UV.x-0.5)*width;
	VERTEX=v;
}

void fragment() {
	float fade = 1.0-smoothstep(0.0,1.0,abs(UV.x*2.0-1.0));
	float length_fade=smoothstep(0.,0.29,UV.y)*(1.-smoothstep(0.78,1.0,UV.y));
	ALBEDO=vec3(.61,.74,.88)*mix(1.,.417,night);
	ALPHA=fade*length_fade*strength;
}
