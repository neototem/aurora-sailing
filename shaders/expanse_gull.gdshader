shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Joint centres in original metre-scale mesh coordinates; all geometry in a
// bird draws in a single opaque pass. Feather palettes come from the model.
instance uniform float arm_angle = 0.0;
instance uniform float hand_angle = 0.0;
instance uniform float sweep_angle = 0.0;
vec2 turn(vec2 p, float angle) {
	float s = sin(angle), c = cos(angle);
	return vec2(c*p.x-s*p.y, s*p.x+c*p.y);
}
void vertex() {
	float sx=sign(VERTEX.x);
	float side=abs(VERTEX.x);
	float a=smoothstep(0.052,0.094,side)*arm_angle;
	float b=smoothstep(0.221,0.300,side)*hand_angle;
	float sweep=smoothstep(0.25,0.34,side)*sweep_angle;
	vec3 p=vec3(side,VERTEX.y,VERTEX.z);
	vec3 n=vec3(sx*NORMAL.x,NORMAL.y,NORMAL.z);
	// The wrist trails the arm in pitch and folds slightly rearwards in
	// recovery. Bend wrist FIRST, then carry the whole hand with the shoulder.
	p.xz=vec2(.246,-.018)+turn(p.xz-vec2(.246,-.018),sweep);
	n.xz=turn(n.xz,sweep);
	p.xy=vec2(.246,.044)+turn(p.xy-vec2(.246,.044),b);
	n.xy=turn(n.xy,b);
	p.xy=vec2(.052,.025)+turn(p.xy-vec2(.052,.025),a);
	n.xy=turn(n.xy,a);
	VERTEX=vec3(sx*p.x,p.y,p.z);
	NORMAL=normalize(vec3(sx*n.x,n.y,n.z));
}
void fragment() {
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.85;
	SPECULAR=.20;
}

