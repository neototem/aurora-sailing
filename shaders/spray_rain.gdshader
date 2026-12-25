shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform float clock;
uniform float storm;
uniform vec3 drift;
uniform vec3 wind;
uniform float budget = 15500.0;
uniform float night = 0.0;
uniform vec3 domain_offset=vec3(0.0);
uniform vec3 to_sun = vec3(0.18,0.75,-0.63);
uniform vec3 key_tint = vec3(0.9,0.89,0.82);
varying flat float strength;
varying flat vec3 tint;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 volume = vec3(44.0,30.0,44.0);
	// The start grid is world-anchored. Avoid camera-centred sheets and
	// dead horizontal bands when the ocean rises or falls below sea level.
	float fall = mix(9.5,18.0,seed.w);
	float carry = mix(1.13,0.85,seed.w);
	vec3 velocity = vec3(wind.x*0.5*carry,-fall,wind.z*0.5*carry);
	vec3 advected = drift*carry + domain_offset + vec3(0.0,-clock*fall,0.0);
	vec3 delta = mod(seed.xyz*volume+advected-eye,volume)-0.5*volume;
	vec3 world = eye+delta;
	vec3 v = (VIEW_MATRIX*vec4(world,1.0)).xyz;
	vec3 tangent = (VIEW_MATRIX*vec4(velocity,0.0)).xyz;
	float dist = length(delta);
	float pixel = max(0.00001,-v.z*2.0/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y));
	// A two-pixel footprint avoids disjoint streaks through temporal/MSAA
	// reconstruction; opacity compensates for the wider footprint.
	float width = max(mix(0.0028,0.0065,seed.w),2.36*pixel);
	vec2 axis=tangent.xy/max(length(tangent.xy),0.0001);
	if(dot(axis,axis)<0.01){ axis=vec2(0.0,1.0); }
	// Cores vary on a larger scale than the periodic volume; they drift
	// through it. A clipped streak never teleports near its wrap boundary.
	vec2 field = (world.xz-domain_offset.xz-drift.xz*0.72)*0.071;
	float lane = sin(field.x+field.y*0.67+0.43*sin(field.y*1.84));
	strength = (0.44+0.56*smoothstep(-0.88,0.70,lane)) * smoothstep(0.85,2.85,dist);
	strength *= (1.0-smoothstep(12.0,21.2,dist))*(1.0-smoothstep(10.2,14.8,abs(delta.y)));
	strength *= smoothstep(0.29,1.48,-v.z)*smoothstep(0.0,64.0,budget-float(INSTANCE_ID));
	strength *= (0.078+0.13*seed.w)*min(1.0,0.011/width)*mix(0.63,1.0,storm);
	if(strength<0.0008){ width=0.0; tangent=vec3(0.0); }
	v += tangent*(UV.y-0.5)*mix(0.009,0.016,seed.w);
	v.xy += vec2(axis.y,-axis.x)*(UV.x-0.5)*width;
	VERTEX=v;
	float light=pow(max(dot(delta/max(dist,0.001),to_sun),0.0),9.0);
	tint=vec3(0.45,0.55,0.65)+key_tint*(0.15+0.77*light);
}

void fragment() {
	float transverse=1.0-smoothstep(0.06,1.0,abs(UV.x*2.0-1.0));
	float taper=smoothstep(0.0,0.24,UV.y)*(1.0-smoothstep(0.68,1.0,UV.y));
	ALBEDO=tint*mix(1.,.417,night);
	ALPHA=transverse*taper*strength;
}
