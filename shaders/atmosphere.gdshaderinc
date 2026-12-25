// Linear scene radiance shared by the sky, environment probes and ocean.
// Keep the solar disc out of this function: water already integrates its own
// specular sun lobe. The HDR panorama supplies the clouds and wide-angle glow.
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun;
uniform float rotation_y;
uniform vec3 sun_color;
uniform float power_sky = 0.71;
uniform float storm = 0.0;
uniform float elevation_bias = 0.0;
uniform float haze = 0.0;

const vec3 SKY_LUMA = vec3(0.2126, 0.7152, 0.0722);

// Preserve cloud texture and chromaticity. No change below the knee; above
// it, smoothly bound captured hotspots without clipping individual channels.
vec3 sky_highlight_shoulder(vec3 color) {
	float luminance = dot(color, SKY_LUMA);
	float excess = max(luminance - 1.25, 0.0);
	float mapped = min(luminance, 1.25) + excess / (1.0 + excess / 2.65);
	return color * (mapped / max(luminance, 0.00001));
}

vec3 radiance(vec3 d, float lod) {
	float azimuth = atan(d.x, -d.z);
	float elevation = asin(clamp(d.y, -1.0, 1.0));
	vec2 uv = vec2(0.5 + (azimuth + rotation_y) / 6.2831853,
			0.5 - max(0.002, elevation - elevation_bias) / 3.1415926);
	vec3 sky = max(textureLod(panorama, uv, lod).rgb * power_sky, vec3(0.0));
	sky = sky_highlight_shoulder(sky);

	// Overcast suppresses chroma and the hard solar source, but retains
	// cloud-value structure from each authored panorama.
	float cloud_cover = smoothstep(0.0, 1.0, storm);
	float luminance = dot(sky, SKY_LUMA);
	float cloud_value = 0.12 + 0.61 * luminance / (0.50 + luminance);
	vec3 overcast = cloud_value * vec3(0.61, 0.74, 0.88);
	sky = mix(sky, overcast, cloud_cover);

	// Match the sea's distant airlight at the geometric horizon. Above it,
	// the longer slant path near the horizon veils the panorama first.
	float forward = pow(max(0.0, dot(d, to_sun)), 6.0);
	vec3 air_base = mix(vec3(0.197, 0.325, 0.451), vec3(0.276, 0.365, 0.458), storm);
	// Sea mist scatters the local sky. Fixed blue airlight previously drew
	// a cold stripe beneath a warm sunset. The shared function keeps sea,
	// visible sky and the reflection probe on one continuous horizon.
	vec3 horizon = mix(air_base, sky, mix(0.72, 0.35, cloud_cover));
	horizon += sun_color * (0.10 * forward * (1.0 - storm));
	float band = 0.024 + 0.037 * cloud_cover + 0.016 * clamp(haze, 0.0, 1.0);
	float airlight = exp(-max(d.y, 0.0) / band);
	return mix(sky, horizon, airlight);
}
