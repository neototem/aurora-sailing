shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// 12 hull stations + velocity and atmosphere, 25 Hz (row zero is live).
uniform sampler2D source_history : filter_linear, repeat_disable;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform sampler2D contact_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float clock;
uniform float recent;
uniform float coverage = 1.0;
uniform float budget = 10240.0;
uniform vec3 to_sun = vec3(0.18, 0.75, -0.63);
uniform vec3 key_tint = vec3(0.9, 0.89, 0.82);

varying flat vec4 particle; // alpha, body/mist class, noise offsets
varying flat vec3 tint;
varying flat float soft_edge;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float bank = step(0.5, seed.z);
	float station = fract(seed.z * 2.0);
	station *= 0.57 + 0.43 * station;
	// Desynchronize individual packet lifecycles. All ages fit the history.
	float life = mix(1.12, 1.46, seed.w);
	float phase = clock / life + seed.x;
	float age = fract(phase) * life;
	float row = age < recent ? age / max(recent, 0.0001) : 1.0 + (age - recent) * 25.0;
	float v = (row + 0.5) / 40.0;
	vec4 p = textureLod(source_history, vec2((0.5 + bank*6.0 + station*5.0)/14.0, v), 0.0);
	vec4 bow = textureLod(source_history, vec2(12.5/14.0, v), 0.0);
	vec4 weather = textureLod(source_history, vec2(13.5/14.0, v), 0.0);

	vec3 direction = normalize(bow.xyz + vec3(0.0,0.0,0.00001));
	vec3 outward = vec3(-direction.z, 0.0, direction.x) * (2.0*bank - 1.0);
	vec3 r = fract(vec3(dot(seed,vec4(43.51,19.38,56.19,84.73)),
		dot(seed,vec4(37.08,70.31,62.47,53.42)),dot(seed,vec4(91.5,17.58,70.46,41.68)))
		+ floor(phase)*vec3(0.618034,0.414214,0.732051));
	float mist = step(mix(0.942,0.895,weather.w), seed.y);
	float sheet = step(0.752,seed.y) - mist;
	float coarse = sheet + mist;
	float birth = clock-age;
	// Pulses stay fixed at launch: a sheet tears into drops, not a flickering fan.
	float packet = sin(9.3*birth-7.7*station+bank*1.8 + 1.7*sin(birth*2.1+bank));
	float burst = smoothstep(-0.72,0.76,packet);
	float energy = (0.53 + 0.94*p.a) * mix(0.78,1.16,burst);
	float lift = energy*(0.8+3.65*r.z*r.z)*(1.0-0.23*sheet);
	float drag = mix(0.42+0.92*r.y, 3.35+1.8*r.y, mist);
	float flight = (1.0-exp(-drag*age))/drag;
	// Analytic drag and gravity: fine mist entrains in the wind; larger drops
	// retain launch momentum and return to the local contact height sooner.
	vec3 launch = outward*energy*(1.16+1.68*r.x) + direction*bow.a*(0.19 + 0.24*r.y);
	vec3 air = weather.xyz*mix(0.30,0.80,mist);
	vec3 grav = vec3(0.0,-9.81,0.0);
	launch.y += lift;
	vec3 terminal = air+grav/drag;
	vec3 world = p.xyz + terminal*age + (launch-terminal)*flight;
	world += (direction*(r.x-0.5)+outward*(r.y-0.5))*(0.21+0.44*age);
	vec3 velocity = terminal+(launch-terminal)*exp(-drag*age);
	float opacity = smoothstep(0.012,0.080,age)*(1.0-smoothstep(0.76,1.0,age/life));
	opacity *= smoothstep(-0.06,0.15,world.y-p.y)*smoothstep(0.105,0.79,p.a);
	opacity *= mix(0.58,1.0,burst)*smoothstep(0.0,64.0,budget-float(INSTANCE_ID));

	vec3 view_p = (VIEW_MATRIX*vec4(world,1.0)).xyz;
	vec2 vel = (VIEW_MATRIX*vec4(velocity,0.0)).xy;
	vec2 axis = vel/max(length(vel),0.0001);
	if (dot(axis,axis) < 0.01) { axis=vec2(0.0,1.0); }
	float pixel = max(0.0001,-view_p.z*2.0/(PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y));
	float width = (0.009+0.034*r.y*r.y)*(1.0-0.35*age);
	width += sheet*(0.038+0.092*r.z)*(0.75+age*0.53);
	width += mist*(0.105+0.20*r.z+0.48*age);
	float diameter = max(width,1.38*pixel);
	float extent = diameter + min(length(vel)*mix(0.014,0.007,mist),0.45) + sheet*0.065;
	opacity *= mix(0.85,0.54,sheet)*(1.0-0.91*mist)*min(1.0,width/diameter)*coverage;
	opacity *= smoothstep(0.52,2.15,-view_p.z);
	if (opacity < 0.0009) { diameter=0.0; extent=0.0; }
	vec2 q = UV-0.5;
	view_p.xy += vec2(axis.y,-axis.x)*q.x*diameter - axis*q.y*extent;
	VERTEX = view_p;
	particle = vec4(opacity,coarse,r.x+age*(0.057+0.049*r.y),r.z-age*0.025);
	soft_edge = mix(0.075,0.31,mist);
	vec3 ray = normalize(world-CAMERA_POSITION_WORLD+vec3(0.00001));
	float forward = pow(max(dot(ray,to_sun),0.0),6.0);
	tint = mix(vec3(0.55,0.69,0.76),vec3(0.34,0.43,0.49),weather.w);
	tint += key_tint*(0.16+0.70*forward)*(0.8+0.2*r.x);
}

void fragment() {
	vec2 q=UV*2.0-1.0;
	float d=dot(q,q);
	float mask=1.0-smoothstep(0.025,1.0,d);
	if(particle.y>0.5){
		vec2 shift=particle.zw;
		float cloud=texture(turbulence,UV*0.274+shift).r;
		float grain=texture(turbulence,UV*0.62-shift).r;
		mask *= smoothstep(0.24,0.71,cloud*0.68+grain*0.32);
		// Opaque depth already includes the displaced water and the hull.
		float depth=textureLod(contact_depth,SCREEN_UV,0.0).r;
		vec4 bg=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,mix(CLIP_SPACE_FAR,1.0,depth),1.0);
		mask *= smoothstep(0.0,soft_edge,VERTEX.z-bg.z/max(bg.w,0.000001));
	}
	ALBEDO=tint;
	ALPHA=mask*particle.x;
}
