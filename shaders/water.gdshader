shader_type spatial;
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler3D swells : filter_linear, repeat_enable;
uniform sampler3D chop : filter_linear, repeat_enable;
uniform sampler3D ripples : filter_linear, repeat_enable;
uniform sampler3D normals_a : filter_linear, repeat_enable;
uniform sampler3D normals_b : filter_linear, repeat_enable;
uniform sampler3D normals_c : filter_linear, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D mirror : filter_linear, repeat_disable;
uniform bool use_mirror=true;
uniform vec3 phase;
uniform vec3 intensity;
uniform float clock;
uniform vec4 cross_k;      // Wave vectors in world XZ (radians/metre).
uniform vec4 cross_state;  // XY wrapped phases, ZW amplitudes in metres.
uniform float boat_speed;
uniform vec2 heading;
uniform vec2 origin;
uniform vec2 stretch;
uniform vec4 stern[24];
uniform vec3 eye_mirror;
uniform mat4 reflected_clip;
uniform float windward;
varying vec3 wpos;
varying vec2 grid;
varying vec3 froth;
varying vec2 wave_slope;
varying vec3 wake_coords; // Signed lateral metres, time of deposition, normalized age.
varying float breaking;
varying vec3 shaded;
varying vec3 glitter;

// Derivative of a smoothstep envelope; used to light the actual displaced
// pressure wave instead of shading a mathematically flat hull reaction.
float smooth_derivative(float lo,float hi,float x){
 float u=clamp((x-lo)/(hi-lo),0.,1.);
 return 6.*u*(1.-u)/(hi-lo);
}

void vertex(){
 vec3 position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec2 p=position.xz;
 float dist=distance(p,CAMERA_POSITION_WORLD.xz);
 grid=p;
 vec4 a=textureLod(swells,vec3(p/208.,phase.x),0.);
 vec4 b=textureLod(chop,vec3(p/42.,phase.y),0.);
 vec4 c=textureLod(ripples,vec3(p/7.872,phase.z),0.);
 vec3 offset=((a.rgb-.5)*6.48*intensity.x+(b.rgb-.5)*1.736*intensity.y*(1.-smoothstep(120.,350.,dist))
 +(c.rgb-.5)*.318*intensity.z*(1.-smoothstep(26.,81.,dist)));
 offset.xz*=vec2(.828,.754)/max(1.,intensity.x*.694);
 vec2 r=p-origin;
 float longitudinal=dot(r,heading);
 vec2 across=vec2(-heading.y,heading.x);
 float sideways=dot(r,across);
 float speed=clamp(boat_speed*.195,0.,1.55);
 // Bow pressure wave and diverging Kelvin arms
 float aft=10.93-longitudinal;
 float beam=abs(sideways);
 float contact=beam-clamp(.318*aft+.33,0.,3.61);
 float edge=abs(contact);
 float vessel=smoothstep(-.21,1.36,aft)*(1.-smoothstep(10.,23.,aft));
 float pressure=.39*exp(-edge*edge*.771)*vessel;
 float kelvin=beam-aft*.33;
 float arm=exp(-.127*kelvin*kelvin)*smoothstep(.5,9.,aft)*(1.-smoothstep(14.,58.,aft));
 float interference=arm*(.16*cos(kelvin*2.3)-.061*cos(aft*.87+kelvin*1.42));
 offset.y+=(pressure+interference)*speed;
 offset.xz*=.47+.53*smoothstep(2.,7.,beam+max(0.,abs(longitudinal)-9.));
 position+=offset;
 // Superimpose independent, long-period swell on the finite FFT tiles.
 // The CPU evaluates the same two phases at the final world XZ.
 vec2 cross_phase=vec2(dot(position.xz,cross_k.xy),dot(position.xz,cross_k.zw))+cross_state.xy;
 position.y+=dot(sin(cross_phase),cross_state.zw);
 vec2 derivative=cos(cross_phase)*cross_state.zw;
 wave_slope=cross_k.xy*derivative.x+cross_k.zw*derivative.y;
 float trail=0.;
 wake_coords=vec3(0.,0.,1.);
 if(dot(r,r)<14161.){
  if(aft>-.21 && aft<58. && beam<28.){
   float dv=smooth_derivative(-.21,1.36,aft)*(1.-smoothstep(10.,23.,aft))
           -smoothstep(-.21,1.36,aft)*smooth_derivative(10.,23.,aft);
   float da=smooth_derivative(.5,9.,aft)*(1.-smoothstep(14.,58.,aft))
           -smoothstep(.5,9.,aft)*smooth_derivative(14.,58.,aft);
   float front=exp(-.127*kelvin*kelvin);
   float oscill=.16*cos(kelvin*2.3)-.061*cos(aft*.87+kelvin*1.42);
   float dp=-1.542*contact*pressure;
   float dk=arm*(-.254*kelvin*oscill-.368*sin(kelvin*2.3)+.08662*sin(aft*.87+kelvin*1.42));
   float dbeam=dp+dk;
   float daft=.39*exp(-edge*edge*.771)*dv-dp*.318*step(0.,.318*aft+.33)*(1.-step(3.61,.318*aft+.33))
              -.33*dk+da*front*oscill+arm*.05307*sin(aft*.87+kelvin*1.42);
   wave_slope+=speed*(across*sign(sideways)*dbeam-heading*daft);
  }
  // The nearest deposited segment supplies both width and material coordinates.
  // Interpolate age *along* it: whitening no longer jumps every station or
  // slews around old water when today's heading changes.
  vec4 prev=vec4(stern[0].xy+heading*.7,0.,stern[0].w);
  float best=150.;
  vec4 hit=vec4(0.);
  for(int i=0;i<24;i++){
   vec4 q=stern[i];
   vec2 e=q.xy-prev.xy;
   float e2=dot(e,e);
   if(e2>.00001){
    float t=clamp(dot(position.xz-prev.xy,e)/e2,0.,1.);
    vec2 d=position.xz-mix(prev.xy,q.xy,t);
    float d2=dot(d,d);
    if(d2<best){
     best=d2;
     float side=dot(d,vec2(e.y,-e.x))*inversesqrt(e2);
     hit=vec4(side,mix(prev.zw,q.zw,t),d2);
    }
   }
   prev=q;
  }
  float age=hit.y;
  float width=2.18+.64*age;
  float across_wake=sqrt(best)/width;
  float envelope=1.-smoothstep(.20,1.,across_wake);
  trail=envelope*(1.-smoothstep(.1,13.,age))*hit.z;
  wake_coords=vec3(hit.x,clock-age,clamp(age/12.,0.,1.));
 }
 froth=vec3(trail,(pressure*1.73+.38*arm)*speed,exp(-edge*.71)*vessel*speed);
 breaking=(a.w-.5)*.973+(b.w-.5)*.88+(c.w-.5)*.38;
 wpos=position;
 VERTEX=position-MODEL_MATRIX[3].xyz;
}
void fragment(){
 vec3 eye=CAMERA_POSITION_WORLD-wpos;
 float dist=length(eye);
 eye=normalize(eye);
 vec2 p=grid;
 vec4 A=texture(normals_a,vec3(p/208.,phase.x));
 vec4 B=texture(normals_b,vec3(p/42.,phase.y));
 vec4 C=texture(normals_c,vec3(p/7.872,phase.z));
 float medium=1.-smoothstep(95.,410.,dist);
 float nearfield=1.-smoothstep(25.,152.,dist);
 float small=1.-smoothstep(13.,91.,dist);
 // The animated 3D normal fields have no mip chain. Remove unresolved
 // slope bands by world-space pixel footprint BEFORE the glint BRDF.
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float band_a=1.-smoothstep(1.30,7.80,footprint);
 float band_b=1.-smoothstep(.263,1.58,footprint);
 float band_c=1.-smoothstep(.062,.37,footprint);
 vec2 slopes=(A.xy-.5)*intensity.x*.868*band_a;
 slopes+=(B.xy-.5)*intensity.y*.727*medium*band_b;
 // A slender sailing hull leaves partially damped capillary waves, not an
 // engine plume. Do not damp either wind swell or the bow pressure normal.
 float slick=1.-.34*clamp(froth.x,0.,1.);
 slopes+=(C.xy-.5)*intensity.z*.53*nearfield*band_c*slick;
 vec4 texA=texture(detail,p*.251+vec2(.021,.069)*clock);
 vec4 texB=texture(detail,p.yx*.427+vec2(.088,-.013)*clock);
 float wind_noise=(.63+texA.w*.49)*(.39+intensity.z*.61);
 slopes+=(texA.xy-.5+(texB.yx-.5)*.67)*.186*small*wind_noise*slick;
 // Preserve normals on the rare, very steep crest.
 float slope_scale=1.303-clamp(breaking,-.185,.319)*1.26;
 slopes+=wave_slope*slope_scale;
 vec3 N=normalize(vec3(-slopes.x,slope_scale,-slopes.y));
 N=normalize(mix(N,vec3(0.,1.,0.),.88*smoothstep(145.,1800.,dist)));
 vec3 R=reflect(-eye,N);
 float NoV=clamp(dot(N,eye),.003,1.);
 float NoL=clamp(dot(N,to_sun),0.,1.);
 float forward_light=max(0.,dot(-eye,to_sun));
 float scatter=pow(forward_light,6.);
 vec3 ocean=vec3(.0017,.029,.052);
 float lift=clamp(.42+.224*wpos.y/max(.59,intensity.x)+.66*breaking,.0,1.3);
 // A breaking lip transmits a directional key, not an equally strong
 // turquoise light through a fully overcast sky.
 float transmitted_key=scatter*(1.-smoothstep(.12,.93,storm));
 float thickness=pow(lift,2.)*(.17+.74*transmitted_key);
 // Wavelength-dependent absorption and light transmitted through crests.
 vec3 trans=vec3(.009,.177,.179)*thickness;
 ocean+=vec3(.002,.031,.047)*lift+trans*1.42+vec3(.001,.011,.017)*NoL;
 ocean*=mix(vec3(1.),vec3(.63,.667,.763),storm);
 vec3 reflected_sky=radiance(normalize(vec3(R.x,abs(R.y),R.z)),3.68);
 // A downward ray meets another water face, not a second inverted sky.
 // Retain broad horizon radiance in shallow troughs before self-occlusion.
 float trough=smoothstep(.025,.34,-R.y);
 vec3 env=mix(reflected_sky,reflected_sky*.39+ocean*.61,trough);
 float shadow=0.;
 vec2 transverse=vec2(-heading.y,heading.x);
 vec2 r=wpos.xz-origin;
 vec2 local=vec2(dot(r,transverse),dot(r,heading));
 float hull=length(local/vec2(3.63,11.46));
 float occlusion=(1.-smoothstep(.61,1.43,hull))*.81;
 if(use_mirror && length(r)<80.){
  vec3 lookup=vec3(wpos.x,0.,wpos.z);
  vec4 v=reflected_clip*vec4(lookup,1.);
  vec2 coords=v.xy/max(.01,v.w)*vec2(.5,-.5)+.5;
  vec2 wobble=vec2(dot(N.xz,vec2(eye.z,-eye.x)),dot(N.xz,eye.xz));
  // Near the waterline a reflected ray travels almost no lateral distance
  // before hitting the hull. Pin its contact, then gradually release the
  // distortion as reflected objects recede across the waves. A soft limit
  // prevents a single steep FFT facet smearing the entire hull silhouette.
  // Half-beam fit to the baked ship.res Y=0 triangle intersections, not
  // a generic ellipse. Body stations -9.5..10.5 m fit within 4.4 cm;
  // the broad easing band accommodates the boat's roll and pitch.
  float station=clamp(local.y,-9.903,11.048);
  float half_beam=max(.12,2.72354-station*(.054794+.0179913*station));
  vec2 gap_axes=vec2(abs(local.x)-half_beam,max(-9.903-local.y,local.y-11.048));
  float gap=length(max(gap_axes,vec2(0.)));
  float contact_lock=mix(.16,1.,smoothstep(.05,4.2,gap));
  vec2 reflection_offset=wobble/(1.+.84*length(wobble));
  coords+=reflection_offset*vec2(.32,.59)*contact_lock*clamp(17./dist,.2,1.7);
  vec4 reflection=texture(mirror,coords);
  float clipper=smoothstep(.0,.039,min(min(coords.x,coords.y),min(1.-coords.x,1.-coords.y)));
  shadow=clipper*reflection.a*(1.-smoothstep(47.,76.,length(r)));
  env=mix(env,reflection.rgb*.93,shadow);
 }
 float fresnel=.021+.946*pow(1.-NoV,4.89);
 env*=vec3(.647,.798,.935)*mix(.684,1.,abs(R.y));
 vec3 color=mix(ocean,env,fresnel)+vec3(.004,.009,.015)*scatter;
 color*=1.-occlusion;
 // Sun glitter with a narrow core and broad lobe.
 vec3 H=normalize(to_sun+eye);
 float NoH=clamp(dot(N,H),.0,1.);
 // Convolve the microfacet lobe with the observed normal variation over
 // this pixel. Unresolved wavelets broaden the sun path instead of blinking.
 vec3 dx=dFdx(N), dy=dFdy(N);
 float variance=min(.009,.35*(dot(dx,dx)+dot(dy,dy)));
 float unresolved=.00085*(1.-band_c)*nearfield+.00055*(1.-band_b)*medium;
 float spread=.000395+min(.0034,dist*.000008)+.00068*storm+variance+unresolved;
 float distribution=spread/(3.14159*pow(1.-NoH*NoH*(1.-spread),2.));
 float solar=(.027+.27*pow(1.-max(.01,dot(eye,H)),5.))*distribution;
 solar*=smoothstep(-.11,.067,dot(N,to_sun))*(1.-storm)*(1.-shadow);
 solar+=.133*pow(NoH,56.)*scatter*(1.-storm);
 // Foam accumulates where the FFT displacement compresses. Its history
 // persists after the crest breaks and decays independently at each scale.
 // World-space foam drifts through the hull pressure envelope. A wave
 // only paints white when it entrains air; the full contact line isn't foam.
 vec2 flow=(B.xy-.5)*.083+(texB.xy-.5)*.033;
 vec4 film=texture(detail,p*.049+vec2(-.005,.008)*clock+flow);
 vec2 oblique=vec2(.8*p.x+.6*p.y,-.6*p.x+.8*p.y);
 vec4 cells=texture(detail,.139*oblique+vec2(-.011,.014)*clock+.073*(film.xy-.5));
 float patch=.66*film.w+.34*cells.w;
 float charge=smoothstep(.29,.74,patch+.29*breaking);
 float cap=.54*A.a+.368*B.a+.07*C.a+max(0.,breaking)*1.19;
 cap*=smoothstep(.27,1.14,intensity.x)*(.886+.533*storm);
 // Stretch the fresh foam along the ship's motion, then allow breakup
 // into the existing world-space cellular sheet as the wake ages.
 // World-space sheet for old water; oriented coordinates for young foam:
 // its time of deposition is fixed at any given point on the historic path.
 float wake_age=clamp(wake_coords.z,0.,1.);
 vec2 filament_uv=vec2(wake_coords.x*.235,wake_coords.y*.29);
 vec4 strands=texture(detail,filament_uv+.11*(film.wx-.5)+.042*(cells.xy-.5));
 float threads=(strands.a-.5)*.66+(cells.a-.5)*.45;
 float filigree=mix(threads,(patch-.5)*.86,smoothstep(.22,.85,wake_age));
 float bow=(froth.y+.21*froth.z)*mix(.13,1.15,charge)*clamp(1.+.41*(patch-.5),.75,1.25);
 // Two turbulent shear edges, with water showing through the quieter centre.
 // Dissipate surface foam before the subsurface bubble veil clears.
 float width=2.18+7.68*wake_age;
 float cross_wake=abs(wake_coords.x)/width;
 float shear=smoothstep(.11,.48,cross_wake)*(1.-smoothstep(.62,1.,cross_wake));
 float bands=mix(.79,1.37,shear)+filigree*.86;
 float churn=froth.x*bands*mix(.72,1.15,film.w)*(1.-.30*wake_age);
 float turbulence=clamp(max(max(churn,bow),cap),0.,1.342);
 float lace=.52*film.z+.31*cells.z+.17*texB.z;
 float density=turbulence+.53*(patch-.5)+.28*(lace-.5);
 // Concentration defines where the breaker is, not a binary white decal.
 // Channel B is a measured-in-texture cellular lace: the dark pits must
 // still expose underlying water even in a fully charged breaker.
 float edge_width=clamp(fwidth(density),.035,.15);
 float crest_cover=smoothstep(.59-edge_width,1.08+edge_width,density)
                   *smoothstep(.14,.72,turbulence);
 float lace_mask=clamp(.64*cells.z+.36*film.z+.19*(texB.z-.5),0.,1.);
 float pore_edge=clamp(fwidth(lace_mask),.012,.11);
 float bubble_film=smoothstep(.31-pore_edge,.72+pore_edge,lace_mask);
 float bubbles=crest_cover*(.12+.85*bubble_film);
 bubbles*=1.-smoothstep(93.,422.,dist);
 // Dark water remains visible through the older, submerged aerated sheet.
 float bed=max(max(.71*froth.x,bow),cap);
 float foam_bed=smoothstep(.19,1.08,bed+.21*(patch-.5))*medium;
 vec3 milk=mix(vec3(.031,.172,.183),vec3(.051,.112,.139),storm);
 color=mix(color,milk,clamp(foam_bed*.39,0.,1.));
 vec3 white=vec3(.542,.662,.71)*(.69+.29*texA.b)+sun_color*NoL*.50;
 color=mix(color,white*mix(1.,.65,storm),bubbles);
 vec3 clear_mist=mix(vec3(.197,.325,.451),vec3(.32,.20,.17),evening);
 vec3 mist=mix(clear_mist,vec3(.156,.211,.255),storm)+sun_color*scatter*.237*(1.-storm);
 // At a grazing view, converge on the scene's own sky radiance, not a
 // fixed blue rim that remains blue during a sunset or overcast transition.
 mist=mix(mist,reflected_sky,.94*(1.-smoothstep(.008,.16,abs(eye.y))));
 float far_haze=1.-exp(-max(.0,dist-35.)*(.00118+storm*.00341));
 shaded=mix(color,mist,far_haze);
 glitter=min(vec3(21.),sun_color*solar*(1.-bubbles)*(1.-far_haze));
 NORMAL=normalize(mat3(VIEW_MATRIX)*N);
 ALBEDO=vec3(1.);
 ROUGHNESS=.062;
}
void light(){
 if(LIGHT_IS_DIRECTIONAL){
  DIFFUSE_LIGHT+=shaded*mix(.474,1.,ATTENUATION)+glitter*ATTENUATION;
 }
}
