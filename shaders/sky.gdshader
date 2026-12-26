shader_type sky;
#include "res://shaders/atmosphere.gdshaderinc"

// Equatorial star chart and LROC mosaic. See notices/Night-sky.txt.
uniform sampler2D lunar_atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stars : filter_linear, repeat_enable;

vec3 star_field(vec3 ray){
 // North celestial pole at 46.5 degrees elevation. Game north is -Z.
 const vec3 pole=vec3(0.,.725374,-.688355);
 const vec3 meridian=vec3(0.,.688355,.725374);
 float declination=asin(clamp(dot(ray,pole),-.999999,.999999));
 float angle=atan(ray.x,dot(ray,meridian));
 vec2 uv=vec2(.5-(angle+4.612+sky_clock*.000072921)*.159155,.5-declination*.31831);
 vec3 luminous=textureLod(stars,uv,0.).rgb;
 float extinction=smoothstep(.018,.297,ray.y);
 float contrast=.15+.85*smoothstep(.024,.46,distance(ray,moving_day?lunar_direction:to_sun));
 return pow(max(vec3(0.),luminous),vec3(1.85))*(.617*extinction*contrast);
}
vec3 moon_disc(vec3 ray,float r){
 float radius=.0114;
 vec3 moon_axis=moving_day?lunar_direction:to_sun;
 vec3 right=normalize(cross(moon_axis,vec3(0.,1.,0.)));
 vec3 top=cross(right,moon_axis);
 vec2 xy=vec2(dot(ray,right),dot(ray,top))/radius;
 float alpha=1.-smoothstep(radius-.00056,radius+.00056,r);
 float z=sqrt(max(.00001,1.-dot(xy,xy)));
 vec3 normal=vec3(xy,z);
 vec2 uv=vec2(.5+atan(xy.x,z)*.159155,.5-asin(clamp(xy.y,-1.,1.))*.31831);
 vec3 albedo=textureLod(lunar_atlas,uv,2.1).rgb;
 // Slightly gibbous, with dim bluish earthshine along the unlit edge.
 float mu=dot(vec3(.464,.136,.875),normal);
 float light=max(.0,mu)/max(.001,z+max(0.,mu));
 return albedo*(vec3(.037,.058,.099)+light*vec3(8.3,8.51,8.84))*alpha;
}
void sky() {
 vec3 d=normalize(EYEDIR);
 vec3 sky_col=radiance(d,0.0);
 if(!AT_CUBEMAP_PASS){
  float transmission=1.-sea_fog*(1.-smoothstep(.024,.86,d.y));
  if(night>0.){
   float r=length(d-(moving_day?lunar_direction:to_sun));
   float veil=night_clouds(d,0.);
   vec3 celestial=star_field(d)*(1.-veil);
   if(r<.013) celestial+=moon_disc(d,r)*(1.-.72*veil);
   celestial+=vec3(.132,.209,.361)*(.00036/(.00032+r*r));
   sky_col+=celestial*(1.-front_coverage(d))*transmission*night;
  }
  if(night<1.){
   float sr=length(d-(moving_day?solar_path.xyz:to_sun));
   float halo=.22*exp(-4300.0*sr*sr);
   float disc=1.-smoothstep(.0040,.00525,sr);
   float clear_sun=1.-smoothstep(.05,.97,storm);
   sky_col+=clear_sun*sun_color*(halo+7.*disc)*(1.-night)*transmission;
  }
 }
 COLOR=sky_col;
}
