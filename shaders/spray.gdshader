shader_type spatial;

render_mode skip_vertex_transform, ambient_light_disabled, specular_disabled, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform float night=0.;

// Twelve waterline contacts, forward vector & speed, and wind & storm level.
// Filtering in two dimensions interpolates along the hull and back in time.
uniform sampler2D source_history : filter_linear, repeat_disable;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform float clock;
uniform float recent;
uniform sampler2D contact_depth : hint_depth_texture, filter_nearest, repeat_disable;

varying flat vec4 particle;
varying flat vec3 tint;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float is_port = step(0.5, seed.z);
	float mix_depth = fract(seed.z * 2.0);
	float near_bow = mix_depth * (0.57 + 0.43 * mix_depth);
	float kind = seed.y;
	float foggy = step(0.942, kind);
	float body = step(0.702, kind) - foggy;
	float coarse = foggy + body;
	float life = 1.43;
	float age = fract(clock / life + seed.x) * life;
	float s = age < recent ? age/max(recent,0.0001) : 1.0 + (age - recent) * 25.0;
	float sample_v = (s + 0.5) / 40.0;
	vec4 p = textureLod(source_history, vec2((0.5+is_port*6.0+near_bow*5.0)/14.0,sample_v),0.0);
	vec4 bow = textureLod(source_history,vec2(12.5/14.0,sample_v),0.0);
	vec4 weather = textureLod(source_history,vec2(13.5/14.0,sample_v),0.0);
	vec3 outboard = vec3(-bow.z,0.,bow.x) * (2.0*is_port-1.0);
	float power = p.a;
	float rand1 = fract(dot(seed,vec4(43.51,19.38,56.19,84.73)));
	float rand2 = fract(dot(seed,vec4(37.08,70.31,62.47,53.42)));
	float rand3 = fract(dot(seed,vec4(91.5,17.58,70.46,41.68)));
	// A breaking crest ejects clustered jets with a wide velocity distribution.
	// Air drag entrains the smallest drops first. The denser water falls back.
	float jet = sin((clock-age)*20.0 + 7.4 * near_bow + is_port * 2.0);
	float curl = sin((clock-age)*7.3 - 13.8*near_bow + is_port*5.);
	float energy = (0.61 + power * 0.88) * (1.0 + jet * 0.13 + curl * 0.085);
	float lift = energy * (1.01 + 3.53 * seed.w * seed.w) * (1.0 - body*0.20 - foggy*0.08);
	float thrust = (1.58 + 1.86*rand1) * energy;
	float drag = 0.47 + rand2 * 0.78 + foggy * 1.29;
	float flight = (1.0-exp(-drag*age))/drag;
	vec3 direction = normalize(bow.xyz);
	vec3 launch = outboard * thrust + direction * bow.a * (0.37 - rand3*0.31);
	vec3 air = weather.xyz * (0.23+foggy*0.38);
	vec3 world = p.xyz + launch*flight + air*(age-flight);
	float gravity = 9.81-foggy*2.22;
	world.y += lift*age - 0.5*gravity*age*age;
	world += (direction*(rand1-0.5) + outboard*(rand2-0.5)) * (0.29 + 0.63*age);
	vec3 velocity = mix(launch, air, 1.0-exp(-drag*age));
	velocity.y += lift-gravity*age;
	float opacity = smoothstep(0.008,0.055,age)*(1.0-smoothstep(-0.08,0.115,p.y-world.y));
	opacity *= 1.0-smoothstep(0.87,1.34,age);
	opacity *= smoothstep(0.11,0.69,power);
	vec3 view_p = (VIEW_MATRIX * vec4(world,1.0)).xyz;
	vec2 view_vel = (VIEW_MATRIX * vec4(velocity,0.)).xy;
	vec2 axis = normalize(view_vel+vec2(0.0001));
	float units = max(0.0001, -view_p.z*2.0/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y));
	float width = (0.006+0.042*rand2*rand2) * (1.0-0.41*age);
	// Sheets fragment in flight, leaving a finer spray at the top of the arc.
	width += body*(0.049+0.109*rand3) * (0.81-0.25*min(age,1.0)) * (1.0-0.19*seed.w);
	width += foggy*(0.127+0.236*rand3+0.44*age);
	float diameter = max(1.24*units,width);
	float extent = diameter + (0.009+0.005*rand1)*length(view_vel) + (body*0.056 + foggy*0.09);
	opacity *= mix(0.86,0.63-0.20*smoothstep(0.12,0.53,age),body) * (1.0-0.903*foggy) * min(1.0,1.13*width/diameter);
	opacity *= smoothstep(0.50,2.70,-view_p.z);
	// Keep triangles from covering the screen after spray has fallen.
	if(opacity<0.001){ diameter=0.; extent=0.; }
	vec2 q = UV - 0.5;
	view_p.xy += vec2(axis.y,-axis.x) * q.x*diameter - axis*q.y*extent;
	VERTEX = view_p;
	particle = vec4(opacity,body+2.0*foggy,rand1+age*.082,rand3);
	tint = mix(vec3(0.33,0.42,0.48),vec3(0.29,0.36,0.425),weather.w);
	tint *= 0.77+rand1*0.39+0.61*pow(rand3,10.0)*(1.0-coarse);
}

void fragment() {
	vec2 point = UV*2.0-1.0;
	float r2=dot(point,point);
	float shape=1.0-smoothstep(0.04,1.0,r2);
	if(particle.y>0.5){
		vec2 shift=particle.zw;
		float cloud=texture(turbulence,UV*0.267+shift).r;
		float fine=texture(turbulence,UV*0.619-shift).r;
		float density=cloud*0.68+fine*0.32;
		// A short broken sheet coexists with a much softer entrained mist.
		if (particle.y<1.5){
			shape*=smoothstep(0.24,0.68,density+0.12-0.18*r2);
		} else {
			shape=pow(shape,1.2)*smoothstep(0.23,0.72,density);
		}
	}
	ALBEDO=vec3(1.0);
	EMISSION=tint*mix(vec3(1.),vec3(.097,.157,.263),night);
	// Fade only larger clusters and mist at opaque hull and water intersections.
	float contact=1.0;
	if(particle.y>0.5){
		float depth=textureLod(contact_depth, SCREEN_UV,0.0).r;
		vec4 bg=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,depth,1.0);
		contact=smoothstep(0.0,0.18,VERTEX.z-bg.z/max(bg.w,0.000001));
	}
	ALPHA=shape*particle.x*contact;
}

void light(){
	// Water particles scatter forward into the sun. Hull and sail shadows
	// dim the direct contribution, while diffuse skylight stays cool.
	if(LIGHT_IS_DIRECTIONAL){
		float forward=pow(max(0.,dot(-VIEW,LIGHT)),6.);
		vec3 sun=min(vec3(1.23),LIGHT_COLOR*0.099);
		DIFFUSE_LIGHT+=sun*(0.48+0.67*forward)*ATTENUATION;
	}
}
