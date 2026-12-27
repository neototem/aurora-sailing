// Local water, no screen texture, depth copy, reflection camera, or UV clock.
shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;
varying vec3 hull;
varying vec2 up_xy;
varying float breadth;

void vertex() {
	hull=VERTEX;
	up_xy=NORMAL.xy;
	breadth=UV.x;
}

// Distance on the submerged ray p - t*up to a halfspace wall, bounded by the
// complete V cell. Planar gravity-ray depth is used for tint, not a refraction
// trace or an extra displacement simulation.
float wall(float clearance, float approach) {
	return approach>0.000001 ? max(clearance,0.0)/approach : 8.0;
}

void fragment() {
	float b=breadth;
	float x=hull.x;
	float y=hull.y;
	vec2 n=up_xy;
	float d=min(wall(b-x,-n.x),wall(b+x,n.x));
	d=min(d,wall(1.05-y,-n.y));
	d=min(d,wall(b*(y+1.4)-0.70*x,b*n.y-0.70*n.x));
	d=min(d,wall(b*(y+1.4)+0.70*x,b*n.y+0.70*n.x));
	float facing=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0);
	float absorption=1.0-exp(-0.95*d/max(0.38,facing));
	float fresnel=0.02+0.98*pow(1.0-facing,5.0);
	ALBEDO=mix(vec3(0.085,0.15,0.118),vec3(0.026,0.065,0.054),absorption);
	ALPHA=clamp(0.035+0.76*absorption+0.38*fresnel,0.035,0.91);
	SPECULAR=0.28;
	ROUGHNESS=0.18;
}
