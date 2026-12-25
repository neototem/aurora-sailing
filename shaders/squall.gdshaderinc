// Source panorama: Mud Road (Pure Sky), CC0. See notices/Squall.txt.
uniform sampler2D squall_clouds : filter_linear_mipmap, repeat_enable;
uniform float squall_time = 0.0;
uniform float squall_flash = 0.0;
uniform float squall_azimuth = 0.0;

vec3 squall_radiance(vec3 d, float lod) {
	// The moving low deck passes faster overhead than at the horizon.
	float h = max(d.y, 0.0);
	vec3 ray = normalize(d + vec3(-.26,0.,-.96) * (h * .168 * sin(.038 * squall_time)));
	float az = atan(ray.x, 1e-7 - ray.z);
	float y = clamp(ray.y * (1.255 - .255 * ray.y), .0, .99998);
	vec2 uv = vec2(.5 + .159155 * az + .00031 * squall_time, .5 - .31831 * asin(y));
	// Remove the exposure gradient of the original capture. Openings in
	// the clouds transmit much more light than the thick parts of the deck.
	float cloud = textureLod(squall_clouds, uv, lod).g;
	float mean = .314 + y * (.302 + .094 * y);
	float light = cloud - mean;
	if (lod < 2.0) {
		float local = textureLod(squall_clouds, uv, 5.4).g;
		vec2 veil_uv = vec2(.181 - 2.0 * uv.x + .00093 * squall_time, uv.y);
		float veil = textureLod(squall_clouds, veil_uv, 1.5).g - mean;
		light += .68 * (cloud - local) + .29 * veil;
	}
	float trans = max(.0, .125 + 1.16 * light);
	float raw_gap = 2.72 * trans * trans;
	float gap = min(.60, raw_gap / (1.0 + .32 * raw_gap));
	vec3 body = vec3(.025, .042, .060) + gap * vec3(.92, 1.0, 1.076);
	// Cold, diffuse sheet lightning behind the cloud, not a surface bolt.
	if (squall_flash > .001) {
		vec3 source = vec3(.974 * sin(squall_azimuth), .225, -.974 * cos(squall_azimuth));
		float r = max(0.0, 1.0 - dot(source, d));
		float glow = .117 + .52 / (1.0 + 6.4 * r) + .63 / (1.0 + 71.0 * r);
		body += vec3(.72,.82,1.0) * (squall_flash * glow * (.41 + 2.4 * trans));
	}
	float mist = .71 * (1.0 - smoothstep(.0,.097,h)) + .29 * (1.0 - smoothstep(.0,.332,h));
	return mix(body, vec3(.176,.228,.274), mist);
}
