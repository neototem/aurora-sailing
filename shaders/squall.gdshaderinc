// Source panorama: Mud Road (Pure Sky), CC0. See notices/Squall.txt.
uniform sampler2D squall_clouds : filter_linear_mipmap, repeat_enable;
uniform float squall_time = 0.0;
uniform float squall_flash = 0.0;
uniform float squall_azimuth = 0.0;

// Directional radiance, not a screen effect: this same field is sampled by the
// view, the sky probe and the reflected water. Only the detailed visible sky
// needs the extra filtered tap for near-cloud relief.
vec3 squall_radiance(vec3 d, float lod) {
	float h = max(d.y, 0.0);
	// Slow wind-sheared advection in direction space keeps the horizon anchored.
	// Using a unit-vector warp avoids a hard longitude seam or a vertical roll.
	vec3 ray = normalize(d + vec3(-.26,0.,-.96) * (h * .132 * sin(.025 * squall_time)));
	float az = atan(ray.x, 1e-7 - ray.z);
	float y = clamp(ray.y * (1.255 - .255 * ray.y), 0.0, .99998);
	vec2 uv = vec2(.5 + .159155 * az + .000245 * squall_time, .5 - .31831 * asin(y));

	// Main bank: derive the relative transmission from measured HDR brightness,
	// correcting the capture's exposure gradient before shaping the cloud.
	float mean = .314 + y * (.302 + .094*y);
	float field = textureLod(squall_clouds, uv, lod).g - mean;
	float transmission = field;
	float coarse = field;
	if (lod < 2.0) {
		coarse = textureLod(squall_clouds, uv, 5.4).g - mean;
		// The lower scud has an independent, slightly faster wind vector; its
		// broad shapes occlude the base of the upper deck rather than simply
		// adding a second, fully opaque panorama.
		vec2 low_uv = vec2(.181 - 2.0*uv.x + .00081*squall_time,
				uv.y + .009*sin(az*2.0 + .003*squall_time));
		float scud = textureLod(squall_clouds, low_uv, 2.4).g - mean;
		transmission += .46*(field-coarse) + .17*scud;
		transmission -= .17*max(0.0, -scud) * smoothstep(.03,.42,h);
	}
	float trans = max(0.0, .135 + 1.17*transmission);
	float raw_gap = 2.50*trans*trans;
	float gap = min(.64, raw_gap/(1.0 + .47*raw_gap));
	float forwards = smoothstep(-.24, .95, dot(d,to_sun));
	// Preserve variations in the optically thick core. Clamping transmission
	// alone reduced large shadowed cloud faces to a single flat colour.
	float thick_scatter = mix(.58,1.18,smoothstep(-.44,.045,transmission));
	vec3 body = thick_scatter * mix(vec3(.027,.040,.054),vec3(.036,.045,.054),forwards)
		+ gap*mix(vec3(.86, .96, 1.01),vec3(1.04,1.00,.93),forwards);

	// Long slant paths reveal precipitation below the cloud base. Rain shafts
	// come from the broad ACTUAL cloud field, not screen-space stripes. Sample
	// at a common cloud-base altitude so a shaft continues down to sea level.
	float base_band = 1.0 - smoothstep(.025, .31, h);
	float shaft = 0.0;
	if (base_band > .001) {
		float bank_y = .44 + .035*sin(az*2.0 + .0025*squall_time);
		float bank = textureLod(squall_clouds,
			vec2(uv.x + .006*(1.0 - smoothstep(.0,.24,h)), bank_y), 5.2).g;
		shaft = (1.0 - smoothstep(.27, .52, bank)) * base_band;
	}
	// The photographed cloud bases remain visible near the geometric horizon;
	// veil with directional daylight instead of ending on a uniform grey strip.
	float haze_weight = .62*exp(-h*14.0) + .22*exp(-h*3.9);
	vec3 air = mix(vec3(.123,.156,.179),vec3(.219,.236,.240),forwards);
	air *= 1.0 - .32*shaft;
	body = mix(body, air, clamp(haze_weight + .16*shaft, 0.0, .93));

	if (squall_flash > .001) {
		vec3 source = vec3(.974*sin(squall_azimuth), .225, -.974*cos(squall_azimuth));
		float r = max(0.0, 1.0-dot(source, d));
		float glow = .065 + .50/(1.0 + 7.5*r) + .70/(1.0 + 78.0*r);
		// Light inside the bank reaches thick-cloud rims and the nearer rain
		// sheet, but the far horizon remains dim relative to the strike.
		float scatter = (.42 + 2.05*trans) * mix(.49,1.0,smoothstep(.01,.23,h));
		body += vec3(.69,.80,1.0) * (squall_flash*glow*scatter);
	}
	return body;
}
