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
vec3 radiance(vec3 d, float lod) {
 float az=atan(d.x,-d.z);
 float elev=asin(clamp(d.y,-.99998,.99998));
 // Pull the lowest texel row above the photographed horizon.
 float h=max(.028,elev-elevation_bias);
 vec2 uv=vec2(.5+(az+rotation_y)/6.2831853,.5-h/3.1415926);
 vec3 raw=textureLod(panorama,uv,lod).rgb*power_sky;
 float dSun=length(to_sun-d);
 float glow=exp(-dSun*2.96);
 float low_sun=1.-smoothstep(.13,.64,to_sun.y);
 float aureole=exp(-max(.0,elev)*3.2)*low_sun;
 vec3 col=pow(max(raw,vec3(.001)),vec3(1.155));
 float luminous=max(.0,dot(col,vec3(.242,.68,.078)));
 // Retain the local colour of silver linings through the ACES shoulder.
 col*=.96/(1.+.39*max(0.,luminous-.415));
 vec3 low_air=mix(vec3(1.10,.87,.719),vec3(1.74,.764,.453),evening);
 vec3 upper_air=mix(vec3(.915,.997,1.094),vec3(1.065,.871,1.078),evening);
 col*=mix(upper_air,low_air,clamp(aureole+low_sun*glow*.52,0.,1.));
 col+=sun_color*(.168*glow+.171*exp(-dSun*8.13));
 col+=evening*glow*vec3(.33,.049,.017);
 vec3 veil=mix(vec3(.416,.531,.612),vec3(.812,.514,.306),glow*low_sun);
 col=mix(col,veil,.54*(1.0-smoothstep(.0,.078,max(0.,d.y))));
 if(storm>.001) col=mix(col,squall_radiance(d,lod),storm);
 return col;
}
