shader_type spatial;
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;
#include "res://shaders/atmosphere.gdshaderinc"
#include "res://shaders/swell.gdshaderinc"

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
uniform float boat_speed;
uniform vec2 heading;
uniform vec2 origin;
uniform sampler2D wake_field : filter_linear, repeat_disable;
uniform bool wake_on=false;
uniform vec2 wake_anchor;
uniform vec2 shift_a;
uniform vec2 shift_b;
uniform vec2 shift_c;
varying vec4 wash;
uniform vec4 stern[24];
uniform vec3 lamps[4];
uniform int trail_length=24;
varying float veil;
uniform mat4 reflected_clip;
varying vec3 wpos;
varying vec2 grid;
varying vec2 swell_slope;
varying vec3 froth;
varying float breaking;
varying vec3 shaded;
varying vec3 glitter;

void vertex(){
 vec3 position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec2 p=position.xz;
 float dist=distance(p,CAMERA_POSITION_WORLD.xz);
 grid=p;
 // Soft large-scale variations in sun and sky transmission under clouds.
 // These periods divide the 1 km floating-origin step.
 vec2 zenith=(p-to_sun.xz*163.+vec2(2.33,8.65)*clock)*.001;
 float curtain=textureLod(detail,zenith,4.41).a+
   .64*textureLod(detail,zenith.yx*2.+vec2(.6,.2),4.18).a;
 veil=smoothstep(.636,1.02,curtain)*(1.-night);
 vec4 a=textureLod(swells,vec3((p+shift_a)/208.,phase.x),0.);
 vec4 b=textureLod(chop,vec3((p+shift_b)/42.,phase.y),0.);
 vec4 c=textureLod(ripples,vec3((p+shift_c)/7.872,phase.z),0.);
 vec3 offset=((a.rgb-.5)*6.48*intensity.x+(b.rgb-.5)*1.736*intensity.y*(1.-smoothstep(120.,350.,dist))
 +(c.rgb-.5)*.318*intensity.z*(1.-smoothstep(26.,81.,dist)));
 offset.xz*=vec2(.828,.754)/max(1.,intensity.x*.694);
 vec2 r=p-origin;
 float longitudinal=dot(r,heading);
 float sideways=dot(r,vec2(-heading.y,heading.x));
 float speed=clamp(boat_speed*.195,0.,1.55);
 // Bow pressure wave and diverging Kelvin arms
 float aft=10.93-longitudinal;
 float beam=abs(sideways);
 float edge=abs(beam-clamp(.318*aft+.33,0.,3.61));
 float vessel=smoothstep(-.21,1.36,aft)*(1.-smoothstep(10.,23.,aft));
 float pressure=.39*exp(-edge*edge*.771)*vessel;
 float kelvin=beam-aft*.33;
 float arm=exp(-.127*kelvin*kelvin)*smoothstep(.5,9.,aft)*(1.-smoothstep(14.,58.,aft));
 float interference=arm*(.16*cos(kelvin*2.3)-.061*cos(aft*.87+kelvin*1.42));
 offset.y+=(pressure+interference)*speed*(wake_on?.659:1.);
 offset.xz*=.47+.53*smoothstep(2.,7.,beam+max(0.,abs(longitudinal)-9.));
 position+=offset;
 vec3 swell=swell_at(position.xz);
 position.y+=swell.x;
 swell_slope=swell.yz;
 float trail=0.;
 wash=vec4(0.);
 if(wake_on) {
  // Compute waves stay in world space after each change of course. Use the
  // displaced coordinates to keep the cusp flush with the hull waterline.
  vec2 st=(position.xz-wake_anchor)/128.+.5;
  if(max(abs(st.x-.5),abs(st.y-.5))<.5) {
   vec2 sx=vec2(.001953125,0.);
   vec2 sy=sx.yx;
   vec4 field=textureLod(wake_field,st,0.);
   float wx=textureLod(wake_field,st+sx,0.).x-textureLod(wake_field,st-sx,0.).x;
   float wz=textureLod(wake_field,st+sy,0.).x-textureLod(wake_field,st-sy,0.).x;
   position.y+=field.r*.84;
   wash=vec4(vec2(wx,wz)*1.63,field.ba);
  }
 } else if(length(r)<119.){
  vec2 prev=origin-heading*7.8;
  for(int i=0;i<trail_length;i++){
   vec2 q=stern[i].xy;
   vec2 e=q-prev;
   vec2 x=position.xz-prev;
   vec2 d=x-e*clamp(dot(x,e)/max(.001,dot(e,e)),0.,1.);
   float age=stern[i].z;
   float width=2.36+age*.69;
   float strength=(1.-smoothstep(0.,width*width,dot(d,d)))*(1.-smoothstep(.0,14.,age));
   trail=max(trail,strength*stern[i].w);
   prev=q;
  }
 }
 froth=vec3(trail,(pressure*1.73+.38*arm)*speed,exp(-edge*.71)*vessel*speed);
 breaking=(a.w-.5)*.973+(b.w-.5)*.88+(c.w-.5)*.38;
 wpos=position;
 VERTEX=position-MODEL_MATRIX[3].xyz;
}
vec3 lamp_glints(vec3 position,vec3 normal,vec3 eye){
 vec3 gold=vec3(1.,.413,.103);
 vec3 shine=vec3(0.);
 for(int i=0;i<4;i++){
  vec3 segment=lamps[i]-position;
  float range_sq=max(1.,dot(segment,segment));
  vec3 direction=normalize(segment);
  if(direction.y<0.) continue;
  vec3 h=normalize(direction+eye);
  float alignment=clamp(dot(normal,h),0.,1.);
  float lobe=pow(alignment,78.)+4.1*pow(alignment,332.);
  vec3 tint=i<2?gold:(i==2?vec3(.92,.056,.014):vec3(.028,.77,.283));
  float visible_side=i<2?1.:smoothstep(-.12,.52,dot(eye.xz,heading));
  shine+=tint*lobe*visible_side*(3.16/(2.+range_sq));
 }
 return shine;
}
void fragment(){
 vec3 eye=CAMERA_POSITION_WORLD-wpos;
 float dist=length(eye);
 eye=normalize(eye);
 vec2 p=grid;
 vec4 A=texture(normals_a,vec3((p+shift_a)/208.,phase.x));
 vec4 B=texture(normals_b,vec3((p+shift_b)/42.,phase.y));
 vec4 C=texture(normals_c,vec3((p+shift_c)/7.872,phase.z));
 float medium=1.-smoothstep(95.,410.,dist);
 float nearfield=1.-smoothstep(25.,152.,dist);
 float small=1.-smoothstep(13.,91.,dist);
 vec2 slopes=(A.xy-.5)*intensity.x*.868;
 slopes+=(B.xy-.5)*intensity.y*.727*medium;
 slopes+=(C.xy-.5)*intensity.z*.53*nearfield;
 slopes+=wash.xy+swell_slope*1.28;
 slopes*=1.-.197*wash.z;
 vec4 texA=texture(detail,p*.251+vec2(.021,.069)*clock);
 vec4 texB=texture(detail,p.yx*.427+vec2(.088,-.013)*clock);
 float wind_noise=(.63+texA.w*.49)*(.39+intensity.z*.61);
 slopes+=(texA.xy-.5+(texB.yx-.5)*.67)*.186*small*wind_noise;
 // Preserve normals on the rare, very steep crest.
 vec3 N=normalize(vec3(-slopes.x,1.303-clamp(breaking,-.185,.319)*1.26,-slopes.y));
 N=normalize(mix(N,vec3(0.,1.,0.),smoothstep(145.,1800.,dist)));
 vec3 R=reflect(-eye,N);
 float NoV=clamp(dot(N,eye),.003,1.);
 float NoL=clamp(dot(N,to_sun),0.,1.);
 float forward_light=max(0.,dot(-eye,to_sun));
 float scatter=pow(forward_light,6.);
 vec3 ocean=vec3(.0017,.029,.052);
 float lift=clamp(.42+.224*wpos.y/max(.59,intensity.x)+.66*breaking,.0,1.3);
 float thickness=pow(lift,2.)*(.23+.77*scatter);
 // Wavelength-dependent absorption and light transmitted through crests.
 vec3 trans=vec3(.005,.157,.187)*thickness;
 ocean+=vec3(.002,.031,.047)*lift+trans*1.244+vec3(.001,.011,.017)*NoL;
 ocean*=mix(vec3(1.),vec3(.63,.667,.763),storm);
 ocean*=mix(vec3(1.),vec3(.108,.154,.224),night);
 vec3 env=radiance(normalize(vec3(R.x,abs(R.y),R.z)),3.68);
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
  coords+=wobble*vec2(.32,.59)*clamp(17./dist,.2,1.7);
  vec4 reflection=texture(mirror,coords);
  float clipper=smoothstep(.0,.039,min(min(coords.x,coords.y),min(1.-coords.x,1.-coords.y)));
  shadow=clipper*reflection.a*(1.-smoothstep(47.,76.,length(r)));
  env=mix(env,reflection.rgb*.93,shadow);
 }
 float fresnel=.021+.946*pow(1.-NoV,4.89);

 env*=vec3(.647,.798,.935)*mix(.684,1.,abs(R.y));
 vec3 color=mix(ocean,env,fresnel)+vec3(.004,.009,.015)*scatter;
 color*=(1.-occlusion)*(1.-.156*veil);
 // Sun glitter with a narrow core and broad lobe.
 vec3 H=normalize(to_sun+eye);
 float NoH=clamp(dot(N,H),.0,1.);
 float spread=.000395+min(.0034,dist*.000008)+.00068*storm;
 float distribution=spread/(3.14159*pow(1.-NoH*NoH*(1.-spread),2.));
 float solar=(.027+.27*pow(1.-max(.01,dot(eye,H)),5.))*distribution;
 solar*=smoothstep(-.11,.067,dot(N,to_sun))*(1.-storm)*(1.-shadow);
 solar+=.133*pow(NoH,56.)*scatter*(1.-storm);
 solar*=mix(1.,.216,night)*(1.-.481*veil);
 // Foam accumulates where the FFT displacement compresses. Its history
 // persists after the crest breaks and decays independently at each scale.
 vec4 film=texture(detail,p*.063+vec2(-.007,.014)*clock+.032*texB.zy);
 vec4 cells=texture(detail,.118*p+.009*clock+.048*film.ww);
 float breakup=(film.w-.5)*.837+(cells.a-.5)*.543+(texA.z-.5)*.28;
 float cap=.54*A.a+.368*B.a+.07*C.a+max(0.,breaking)*1.19;
 cap*=smoothstep(.27,1.14,intensity.x)*(.886+.533*storm);
 // Fresh aerated water follows the vessel. Streaks stretch along the
 // local flow, break up as the foam expands, and decay into small bubbles.
 float drag_age=max(.0,10.6-local.y)/max(1.6,boat_speed);
 vec2 filament_uv=local*vec2(.247,.068)+vec2(.014,-.005+boat_speed*.055)*clock;
 vec4 strands=texture(detail,filament_uv+.056*(film.wx-.5));
 float filaments=(strands.a-.51)*.755+(cells.a-.5)*.45;
 float trailing=smoothstep(.0,7.,drag_age);
 float filigree=mix(filaments,breakup,trailing);
 float layer=clamp(max(froth.x*.914,froth.y+.231*froth.z),0.,1.035);
 if(wake_on) {
  float main_wash=clamp(wash.z*.979+wash.w*.244,.0,1.12);
  layer=max(main_wash,layer*.832);
 }
 float wake=layer*(.974+filigree*.923);
 float turbulence=clamp(max(wake,cap*.938),0.,1.094);
 float air=clamp(turbulence+breakup*.962,0.,1.28);
 float lace=film.z*.45+cells.z*.63+texB.z*.23;
 float bubbles=smoothstep(.773,1.216,air+lace*.406)*smoothstep(.134,.698,turbulence);
 bubbles*=clamp(.839+.294*(texA.z-.5)+.314*(cells.z-.5)+.217*(film.w-.5),.37,1.0);
 bubbles*=1.-smoothstep(93.,422.,dist);
 float foam_bed=smoothstep(.113,.947,turbulence+breakup*.32)*medium;
 vec3 milk=mix(vec3(.021,.271,.269),vec3(.044,.137,.17),storm);
 milk*=mix(vec3(1.),vec3(.076,.125,.186),night);
 float underwash=wash.w*(.63+.44*film.z+.283*texB.a);
 color=mix(color,milk,clamp(foam_bed*.433+underwash*.374,0.,.864));
 vec3 white=vec3(.498,.621,.707)*(.55+.494*texA.b)+sun_color*NoL*.587;
 white*=mix(vec3(1.),vec3(.066,.097,.153),night);
 white*=1.-.124*veil;
 color=mix(color,white*mix(1.,.63,storm),bubbles);
 vec3 mist=mix(vec3(.201,.321,.403),vec3(.156,.211,.255),storm)+sun_color*scatter*.143*(1.-storm);
 float far_haze=1.-exp(-max(.0,dist-35.)*(.00118+storm*.00418));
 // Rain and storm clouds scatter cool illumination close to the water.
 color=mix(color,color*vec3(.794,.811,.81)+vec3(.0095,.015,.022)*(1.-night*.827),storm*.734);
 if(storm>.001) mist=mix(mist,vec3(.176,.228,.274),storm);
 // Forward scattering warms distant water under a low sun. Diffuse
 // cloud cover removes the hard solar shadow during a squall.
 float late=1.-smoothstep(.18,.49,to_sun.y);
 mist=mix(mist,vec3(.386,.342,.302)+sun_color*.264*scatter,late*(1.-storm)*.72);
 mist=mix(mist,vec3(.019,.034,.064),night);
 color+=squall_flash*storm*vec3(.061,.124,.187)*(.29+fresnel+.49*bubbles);
 shaded=mix(color,mist,far_haze);
 glitter=min(vec3(21.),sun_color*solar*(1.-bubbles)*(1.-far_haze));
 if(night>.5 && length(r)<28.){
  glitter+=lamp_glints(wpos,N,eye)*(1.-bubbles*.81)*(1.-smoothstep(18.,28.,length(r)));
 }
 NORMAL=normalize(mat3(VIEW_MATRIX)*N);
 ALBEDO=vec3(1.);
 ROUGHNESS=.062;
}
void light(){
 if(LIGHT_IS_DIRECTIONAL){
  DIFFUSE_LIGHT+=shaded*mix(mix(.543,.944,storm),1.,ATTENUATION)+glitter*mix(ATTENUATION,1.,night*.769);
 }
}
