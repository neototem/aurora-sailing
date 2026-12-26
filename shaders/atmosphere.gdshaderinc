// Linear scene radiance shared by the sky, environment probes and ocean.
// Keep the solar disc out of this function: water already integrates its own
// specular sun lobe. The HDR panorama supplies the clouds and wide-angle glow.
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform sampler2D day_panorama : filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun;
uniform bool moving_day = false;
uniform vec4 solar_path = vec4(0.,1.,0.,0.);
uniform vec3 lunar_direction = vec3(0.,1.,0.);
uniform vec4 day_interpolation = vec4(0.);
uniform float light_visibility = 1.;
uniform float sea_fog = 0.;
uniform vec3 fog_color = vec3(.413,.494,.557);
uniform vec2 bank_direction = vec2(-.766,-.6428);

uniform float rotation_y;
uniform vec3 sun_color;
uniform float power_sky = 0.71;
uniform float storm = 0.0;
uniform float elevation_bias = 0.0;
uniform float haze = 0.0;
uniform float evening = 0.0;
uniform float night = 0.0;
uniform float sky_clock = 0.0;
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

float night_clouds(vec3 d,float lod){
 float y=clamp(d.y,.0,.99998);
 float az=atan(d.x,.00001-d.z);
 vec2 uv=vec2(.5+.159155*az+sky_clock*.00041,.5-.31831*asin(y));
 float v=textureLod(squall_clouds,uv,lod).g;
 float density=smoothstep(-.096,.15,(.314+y*(.302+.094*y))-v);
 return density*mix(.96,.62,smoothstep(.014,.5,y));
}
vec3 moonlit_air(vec3 d,float lod){
 float h=max(0.,d.y);
 float r=length((moving_day?lunar_direction:to_sun)-d);
 float cloud=night_clouds(d,lod);
 vec3 layer=mix(vec3(.035,.062,.104),vec3(.0028,.008,.023),1.-exp(-h*6.2));
 float halo=.0048/(.0064+r*r)+.36*exp(-r*4.);
 layer+=vec3(.074,.129,.221)*halo;
 layer=mix(layer,vec3(.006,.013,.027)+vec3(.034,.067,.115)*halo,cloud*.67);
 return layer;
}

// One front arrives at the horizon before enveloping the zenith.
float front_coverage(vec3 d) {
	float s = clamp(storm, 0.0, 1.0);
	float front = dot(d.xz, bank_direction);
	float onset = 0.80 * (1.0 - max(d.y, 0.0)) * front - 0.12 * d.y;
	return smoothstep(0.0, 1.0, s + s * (1.0 - s) * onset);
}
vec3 blend_bank(vec3 clear_air, vec3 bank, vec3 d, vec3 storm_air) {
	float s = clamp(storm,0.0,1.0);
	float cloud_cover = front_coverage(d);
	float core = 1.0 - smoothstep(.052,.28,dot(bank,SKY_LUMA));
	float weight = clamp(cloud_cover + .58*s*(1.0-s)*(core-.37), 0.0, 1.0);
	vec3 amplitude = mix(sqrt(max(clear_air,vec3(0.0))),sqrt(max(storm_air,vec3(0.0))),weight);
	return amplitude*amplitude;
}

// Main's advected panorama and seamless cycle are shared by sky and water.
// The drift dies off near the sun so the bright HDR core remains registered
// to the directional light. Mip-filter the very shallow horizon sample.
// Register each HDR survey on its own photographed solar elevation.
// Preserve the horizon when the sun climbs: translating the entire sky
// vertically would smear a single row of cloud across the lower hemisphere.
float aligned_altitude(float elev, float bias) {
 if(!moving_day) return max(.028,elev-bias);
 float target=max(.025,asin(clamp(solar_path.y,-.99998,.99998)));
 float source=target-bias;
 float line=elev<target ? source*elev/target :
       source+(elev-target)*(1.570796-source)/(1.570796-target);
 return max(.028,line);
}
vec3 moving_sky(vec3 d, float lod, float offset) {
	vec3 ray=normalize(d+vec3(.257,0.,.966)*max(d.y,0.)*offset);
	float az=atan(ray.x,.000001-ray.z);
	float elev=asin(clamp(ray.y,-.99998,.99998));
	float v=aligned_altitude(elev,elevation_bias);
	vec2 uv=vec2(.5+(az+rotation_y)*.159155,.5-v*.31831);
	float blur=lod+(1.-smoothstep(.009,.057,elev))*1.8;
 vec3 c=textureLod(panorama,uv,blur).rgb;
 if(day_interpolation.x>0.){
  vec2 uv2=vec2(.5+(az+day_interpolation.y)*.159155,.5-aligned_altitude(elev,day_interpolation.w)*.31831);
  c=mix(c,textureLod(day_panorama,uv2,blur).rgb*day_interpolation.z,day_interpolation.x);
 }
 return c;
}

vec3 night_air(vec3 d, float lod) {
		// Moonlit cloud absorption uses the same directional squall geometry.
		// The dark sky remains dark in overcast; flashes still scatter visibly.
		if (storm <= .0001) { return moonlit_air(d,lod); }
		vec3 bank = squall_radiance(d,lod);
		vec3 dark_bank = bank*vec3(.673,.849,1.04)*(.126+.79*squall_flash);
		if (storm >= 1.0) { return dark_bank; }
		return blend_bank(moonlit_air(d,lod),bank,d,dark_bank);
}
vec3 daylight_air(vec3 d, float lod) {
	// The uniform endpoint needs neither the clear panorama nor a transition.
	if (storm >= 1.0) {
		return squall_radiance(d, lod);
	}
	float elevation = asin(clamp(d.y,-1.0,1.0));
	float cycle=fract(sky_clock*.00282+.5);
	float drift=.40*smoothstep(.058,.384,distance(d,to_sun));
	vec3 raw=moving_sky(d,lod,drift*(cycle-.5));
	float blend=smoothstep(.234,.49,abs(cycle-.5));
	if (blend>0.0) {
		raw=mix(raw,moving_sky(d,lod,drift*(fract(cycle+.5)-.5)),blend);
	}
	vec3 sky=max(raw*power_sky,vec3(0.0));
	// Late daylight retains the warm low-angle / cooler upper-air grade of
	// the authored sunset, before the highlight shoulder preserves cloud detail.
	float low_sun = 1.0 - smoothstep(0.13, 0.64, to_sun.y);
	float aureole = exp(-max(0.0, elevation) * 3.2) * low_sun;
	vec3 low_air = mix(vec3(1.025, 0.965, 0.93), vec3(1.26, 0.89, 0.73), evening);
	vec3 upper_air = mix(vec3(0.975, 1.0, 1.025), vec3(1.035, 0.94, 1.04), evening);
	sky *= mix(upper_air, low_air, clamp(aureole, 0.0, 1.0));
	sky = sky_highlight_shoulder(sky);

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
	if (storm > 0.0001) {
		vec3 bank = squall_radiance(d,lod);
		return blend_bank(clear_sky,bank,d,bank);
	}
	return clear_sky;
}

// The same smooth twilight transition is used in the sky, the reflection
// probe and the sea. Only the direct disc is drawn by the background pass.
vec3 radiance(vec3 d,float lod){
 vec3 air=vec3(0.);
 if(night<1.){
  air=daylight_air(d,lod);
  if(moving_day){
   float low=exp(-max(0.,d.y)*3.6);
   vec3 dusk=mix(vec3(.124,.196,.369),vec3(.794,.327,.207),low);
   air*=mix(vec3(1.),dusk,solar_path.w);
  }
 }
 if(night>0.) air=mix(air,night_air(d,lod),night);
 return mix(air,fog_color,sea_fog*(1.-smoothstep(.04,.78,d.y)));
}
