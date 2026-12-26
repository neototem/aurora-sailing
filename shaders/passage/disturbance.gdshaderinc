// Expanding splash slick and capillary train. Both feed existing optics.
uniform vec4 impact_region=vec4(0.);
uniform int impact_count=0;
uniform vec4 impact_rings[12]; // world XZ, fraction of lifetime, local scale
vec3 ripple_field(vec2 pos,float noise,float coarseness){
 if(impact_count==0 || any(greaterThan(abs(pos-impact_region.xy),impact_region.zw))) return vec3(0.);
 vec3 fx=vec3(0.);
 for(int i=0;i<impact_count;i++){
  vec4 arc=impact_rings[i];
  vec2 d=(pos-arc.xy)/arc.w;
  float r=length(d);
  if(r>4.4) continue;
  float t=arc.z;
  float life=(1.-smoothstep(.08,1.,t))*smoothstep(.0,.051,t);
  float crest=r-.17-3.72*sqrt(t*t*.71+.29*t)+.64*(noise-.52)+.34*(coarseness-.53);
  float halo=exp(-crest*crest*1.93)*life;
  float lobe=sin(crest*13.9+.24*noise)*(.085+.074*coarseness);
  fx.xy+=d/max(.04,r)*(lobe*halo);
  float core=1.-smoothstep(.11,1.+1.43*t,r+noise*.43);
  float curl=exp(-crest*crest*8.26)*(.57+.54*coarseness);
  fx.z+=life*(1.39*core*(1.-t)+.821*curl*(1.-t*.48));
 }
 return fx;
}
