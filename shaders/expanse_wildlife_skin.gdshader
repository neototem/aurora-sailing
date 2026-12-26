shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float stroke = 0.0;
uniform float drive : hint_range(0.0,1.0) = 1.0;

void vertex() {
	// +Z points aft. Travelling dorso-ventral flex increases down the
	// peduncle; the flukes keep their section rather than scaling flat.
	float s = max(VERTEX.z + 0.25, 0.0);
	float a = (0.052 + 0.15 * drive);
	float k = 0.95;
	float phi = stroke - k*s;
	float bend = a*s*s*sin(phi);
	float slope = a*(2.0*s*sin(phi)-k*s*s*cos(phi));
	float angle = atan(slope);
	float c = cos(angle), sn = sin(angle);
	float old_y = VERTEX.y;
	VERTEX.y = old_y*c + bend;
	VERTEX.z -= old_y*sn;
	NORMAL.yz = mat2(vec2(c,-sn),vec2(sn,c))*NORMAL.yz;
}
void fragment() {
	// Pigment grade calibrated against the strong marine skylight:
	// compress the dark cape more than the yellow flank or pale belly.
	// Dielectric reflections are added by the engine, not baked in.
	vec3 c=COLOR.rgb;
	ALBEDO=mix(pow((c+0.055)/1.055,vec3(2.4)),c/12.92,lessThanEqual(c,vec3(0.04045)));
	ROUGHNESS=0.36;
	SPECULAR=0.41;
	#include "res://shaders/passage/capture.gdshaderinc"
}
