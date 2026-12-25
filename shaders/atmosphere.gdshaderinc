#include "res://shaders/squall.gdshaderinc"
// Both the visible sky and the ocean BRDF sample the same linear radiance.
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun;
uniform float rotation_y;
uniform vec3 sun_color;
uniform float power_sky=0.71;
uniform float storm=0.0;
uniform float elevation_bias=0.0;
uniform float evening=0.;
uniform float night=0.;
uniform float sky_clock=0.;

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
 float r=length(to_sun-d);
 float cloud=night_clouds(d,lod);
 vec3 layer=mix(vec3(.035,.062,.104),vec3(.0028,.008,.023),1.-exp(-h*6.2));
 float halo=.0048/(.0064+r*r)+.36*exp(-r*4.);
 layer+=vec3(.074,.129,.221)*halo;
 layer=mix(layer,vec3(.006,.013,.027)+vec3(.034,.067,.115)*halo,cloud*.67);
 if(storm>.001){
  vec3 squall=squall_radiance(d,lod);
  float exposure=.126+.79*squall_flash;
  layer=mix(layer,squall*vec3(.673,.849,1.04)*exposure,storm);
 }
 return layer;
}
// Displace the cloud dome at a speed proportional to apparent altitude.
// Crossfade two moving directions to keep the short exposure bounded.
vec3 moving_sky(vec3 d,float lod,float offset){
 vec3 ray=normalize(d+vec3(.257,0.,.966)*max(d.y,0.)*offset);
 float az=atan(ray.x,.000001-ray.z);
 float elev=asin(clamp(ray.y,-.99998,.99998));
 // Feather the floor above the photographed horizon. Reduce vertical
 // streaking of the lowest row of clouds with a broader horizon sample.
 float h=max(.028,elev-elevation_bias);
 vec2 uv=vec2(.5+(az+rotation_y)*.159155,.5-h*.31831);
 return textureLod(panorama,uv,lod+(1.-smoothstep(.009,.057,elev))*3.7).rgb;
}
vec3 radiance(vec3 d, float lod) {
 if(night>.5) return moonlit_air(d,lod);
 float dSun=length(to_sun-d);
 float glow=exp(-dSun*2.96);
 float low_sun=1.-smoothstep(.13,.64,to_sun.y);
 float aureole=exp(-max(.0,d.y)*3.2)*low_sun;
 float cloud_cycle=fract(sky_clock*.00282+.5);
 float drift=.638*smoothstep(.058,.384,dSun);
 vec3 raw=moving_sky(d,lod,drift*(cloud_cycle-.5));
 float blend=smoothstep(.234,.49,abs(cloud_cycle-.5));
 if(blend>0.) raw=mix(raw,moving_sky(d,lod,drift*(fract(cloud_cycle+.5)-.5)),blend);
 vec3 col=pow(max(raw*power_sky,vec3(.001)),vec3(1.155));
 float luminous=max(.0,dot(col,vec3(.242,.68,.078)));
 // Retain the local colour of silver linings through the ACES shoulder.
 col*=.96/(1.+.39*max(0.,luminous-.415));
 vec3 low_air=mix(vec3(1.10,.87,.719),vec3(1.74,.764,.453),evening);
 vec3 upper_air=mix(vec3(.915,.997,1.094),vec3(1.065,.871,1.078),evening);
 col*=mix(upper_air,low_air,clamp(aureole+low_sun*glow*.52,0.,1.));
 col+=sun_color*(.168*glow+.171*exp(-dSun*8.13));
 col+=evening*glow*vec3(.33,.049,.017);
 vec3 veil=mix(vec3(.394,.50,.628),vec3(.805,.522,.338),glow*low_sun);
 col=mix(col,veil,.71*(1.0-smoothstep(.0,.084,max(0.,d.y))));
 if(storm>.001) col=mix(col,squall_radiance(d,lod),storm);
 return col;
}
