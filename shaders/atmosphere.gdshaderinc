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
uniform float evening = 0.0;
#include "res://shaders/squall.gdshaderinc"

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
			0.5 - max(0.028, elevation - elevation_bias) / 3.1415926);
	vec3 sky = max(textureLod(panorama, uv, lod).rgb * power_sky, vec3(0.0));
	// Late daylight retains the warm low-angle / cooler upper-air grade of
	// the authored sunset, before the highlight shoulder preserves cloud detail.
	float low_sun = 1.0 - smoothstep(0.13, 0.64, to_sun.y);
	float aureole = exp(-max(0.0, elevation) * 3.2) * low_sun;
	vec3 low_air = mix(vec3(1.025, 0.965, 0.93), vec3(1.26, 0.89, 0.73), evening);
	vec3 upper_air = mix(vec3(0.975, 1.0, 1.025), vec3(1.035, 0.94, 1.04), evening);
	sky *= mix(upper_air, low_air, clamp(aureole, 0.0, 1.0));
	sky = sky_highlight_shoulder(sky);

	float cloud_cover = smoothstep(0.0, 1.0, storm);

	// Match the sea's distant airlight at the geometric horizon. Above it,
	// the longer slant path near the horizon veils the panorama first.
	float forward = pow(max(0.0, dot(d, to_sun)), 6.0);
	vec3 air_base = mix(vec3(0.197, 0.325, 0.451), vec3(0.32, 0.20, 0.17), evening);
	// Sea mist scatters the local sky. Fixed blue airlight previously drew
	// a cold stripe beneath a warm sunset. The shared function keeps sea,
	// visible sky and the reflection probe on one continuous horizon.
	vec3 horizon = mix(air_base, sky, 0.72);
	horizon += sun_color * (0.10 * forward);
	float band = 0.024 + 0.016 * clamp(haze, 0.0, 1.0);
	float airlight = exp(-max(d.y, 0.0) / band);
	vec3 clear_sky = mix(sky, horizon, airlight);
	// The authored moving, HDR-sourced squall already includes horizon mist.
	// Do not replace a storm's texture with a flat procedural overcast.
	if (cloud_cover > 0.0001) {
		return mix(clear_sky, squall_radiance(d, lod), cloud_cover);
	}
	return clear_sky;
}
