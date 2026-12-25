// Both the visible sky and the ocean BRDF sample the same linear radiance.
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun;
uniform float rotation_y;
uniform vec3 sun_color;
uniform float power_sky=0.71;
uniform float storm=0.0;
uniform float elevation_bias=0.0;
uniform float haze=0.0;
vec3 radiance(vec3 d, float lod) {
 float az=atan(d.x,-d.z);
 float elev=asin(clamp(d.y,-.99998,.99998));
 vec2 uv=vec2(.5+(az+rotation_y)/6.2831853,.5-max(.002,elev-elevation_bias)/3.1415926);
 vec3 col=min(textureLod(panorama,uv,lod).rgb*power_sky,vec3(10.0));
 float dSun=length(to_sun-d);
 float glow=exp(-dSun*2.96);
 vec3 horizon=mix(vec3(.65,.86,1.04),vec3(1.36,.976,.626),glow);
 col=pow(max(col,vec3(.001)),vec3(1.23))*vec3(1.016,1.00,.986);
 col=mix(col,col*sun_color*1.55,.81*glow)+sun_color*(.29*glow+.63*exp(-dSun*9.32));
 col=mix(col,horizon, .39*(1.0-smoothstep(.0,.044,max(0.,d.y))));
 float overcast=.25+.61*dot(min(vec3(1.0),col),vec3(.23,.67,.1));
 vec3 clouds=vec3(.226,.298,.372)*overcast;
 clouds=mix(clouds,vec3(.32,.411,.50),exp(-max(0.,d.y)*7.)*.677);
 return mix(col,clouds,storm);
}
