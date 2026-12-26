// Expanding splash slick and capillary train. Both feed existing optics.
uniform vec4 impact_region=vec4(0.);
uniform int impact_count=0;
uniform vec4 impact_rings[12]; // world XZ, fraction of lifetime, local scale
uniform vec4 gas_packets[12];
uniform sampler2D air_response : filter_linear_mipmap, repeat_enable;
vec4 ripple_field(vec2 pos,float noise,float coarseness,vec2 view_slope){
 if(impact_count==0 || any(greaterThan(abs(pos-impact_region.xy),impact_region.zw))) return vec4(0.);
 vec4 fx=vec4(0.);
 for(int i=0;i<impact_count;i++){
  vec4 arc=impact_rings[i];
  vec2 d=(pos-arc.xy)/arc.w;
  float r=length(d);
  if(r>4.4+2.7/arc.w) continue;
  // The projected ray intersects a widening ellipsoidal plume, with
  // upward drift and signed horizontal travel from the crossing.
  vec4 gas=gas_packets[i];
  vec2 trail=gas.xy/arc.w;
  vec2 probe=d+view_slope*(gas.z/arc.w);
  float projection=clamp(dot(probe,trail)/max(.0001,dot(trail,trail)),0.,1.);
  vec2 radial=probe-trail*projection;
  float sigma=.68+arc.z*.85;
  float swirl=(noise-.52)*.58+(coarseness-.45)*.37;
  float pocket=exp(-dot(radial,radial)/(sigma*sigma))*(.74+.51*projection+swirl);
  float mist=pocket*gas.w*exp(-.72*gas.z);
  fx.w+=(1.-fx.w)*clamp(mist,0.,.968);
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

// Optically resolve the largest air inclusions within a few metres.
// Mips integrate smaller bubbles into soft scattered light at a distance.
vec2 wet_beads(vec2 p,float footprint_m,float age_s,vec2 normal_shear,float volume){
 if(volume<.01 || footprint_m>.059) return vec2(.0);
 vec2 address=p+normal_shear*.03;
 float level=max(.0,log2(max(.001,footprint_m)*768.));
 vec4 near_gas=textureLod(air_response,address+age_s*vec2(.023,.014),level);
 vec4 deep_gas=textureLod(air_response,address.yx*2.-age_s*vec2(.083,.031),level+1.);
 float patches=clamp(near_gas.a*.78+deep_gas.a*.22,.02,1.);
 float strength=smoothstep(.1,.81,patches+volume*.28)*volume*(1.-smoothstep(.012,.059,footprint_m));
 float return_light=.77*near_gas.r+.45*near_gas.b+.24*deep_gas.b;
 return vec2(return_light,near_gas.g)*strength;
}
