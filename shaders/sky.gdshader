shader_type sky;
#include "res://shaders/atmosphere.gdshaderinc"

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sky_col = radiance(d, 0.0);
	if (!AT_CUBEMAP_PASS) {
		// 0.53-degree apparent diameter; the HDRI provides the broad aureole.
		// Only the visible sky sees the bright core. PBR and water already
		// receive the actual DirectionalLight3D or an explicit glint.
		float separation = length(d - to_sun);
		float disc = 1.0 - smoothstep(0.0040, 0.00525, separation);
		float aureole = 0.22 * exp(-4300.0 * separation * separation);
		float clear_sun = 1.0 - smoothstep(0.05, 0.97, storm);
		sky_col += sun_color * ((7.0 * disc + aureole) * clear_sun);
	}
	COLOR = sky_col;
}
