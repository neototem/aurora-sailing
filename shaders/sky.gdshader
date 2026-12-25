shader_type sky;
#include "res://shaders/atmosphere.gdshaderinc"
void sky() {
 vec3 d=normalize(EYEDIR);
 vec3 sky_col=radiance(d,0.0);
 float r=length(d-to_sun);
 float halo=exp(-13.*r)*.306 + .00121/(.00082+r*r);
 float disc=1.-smoothstep(.0069,.0078,r);
 if (AT_CUBEMAP_PASS) {
  COLOR=min(sky_col,vec3(2.6));
 } else {
  COLOR=sky_col+(1.-storm)*sun_color*(halo+7.0*disc);
 }
}
