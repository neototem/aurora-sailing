shader_type spatial;
render_mode world_vertex_coords, cull_disabled;

uniform sampler3D swells : filter_linear, repeat_enable;
uniform sampler3D chop : filter_linear, repeat_enable;
uniform sampler3D ripples : filter_linear, repeat_enable;
uniform sampler2D lattice : filter_linear, repeat_disable;
uniform vec3 phase;
uniform vec3 intensity;
uniform vec4 cross_k;
uniform vec4 cross_state;
uniform bool six_trains=false;
uniform vec4 long_waves[6]; // xy=k, z=rebased phase, w=amplitude
uniform vec2 shift_a;
uniform vec2 shift_b;
uniform vec2 shift_c;
uniform bool wake_on=false;
uniform vec2 wake_anchor;
uniform sampler2D wake_field : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 heading = vec2(0.,-1.);
uniform float speed;
uniform float clock;
uniform float storm;
uniform float half_grid=210.;
uniform vec2 drift;
varying flat float pigment;
varying float submerged;

// The ocean doesn't render a continuous FFT: it renders two triangles per
// nonlinear lattice square. Place blades on those *same* triangles even on
// low quality. Sampling the continuous FFT directly can leave small wrack
// floating above a rendered trough, especially in the far crane view.
float edge_coord(float index) {
 float u=index/half_grid, u2=u*u, u4=u2*u2, u8=u4*u4;
 return u*(35.+135.*u2+314.*u2*u4+2180.*u8*u8);
}
float lower_edge(float p) {
 float a=abs(p);
 float i=floor(textureLod(lattice,vec2((min(a,256.)*4.+.5)/1025.,.5),0.).r);
 // Correct the minute interpolation error right on a grid boundary.
 if(edge_coord(i)>a) i-=1.;
 else if(edge_coord(i+1.)<=a) i+=1.;
 return p>=0.?i:-i-1.;
}
vec3 ocean_point(vec2 p,vec2 eye) {
 float dist=distance(p,eye);
 vec3 d=(textureLod(swells,vec3((p+shift_a)/208.,phase.x),0.).rgb-.5)*6.48*intensity.x
       +(textureLod(chop,vec3((p+shift_b)/42.,phase.y),0.).rgb-.5)*1.736*intensity.y*(1.-smoothstep(120.,350.,dist))
       +(textureLod(ripples,vec3((p+shift_c)/7.872,phase.z),0.).rgb-.5)*.318*intensity.z*(1.-smoothstep(26.,81.,dist));
 vec2 r=p-origin; float along=dot(r,heading), beam=abs(dot(r,vec2(-heading.y,heading.x))), aft=10.93-along;
 float edge=beam-clamp(.318*aft+.33,0.,3.61), kelvin=beam-aft*.33;
 float pressure=.39*exp(-edge*edge*.771)*smoothstep(-.21,1.36,aft)*(1.-smoothstep(10.,23.,aft));
 float arm=exp(-.127*kelvin*kelvin)*smoothstep(.5,9.,aft)*(1.-smoothstep(14.,58.,aft));
 d.y+=(pressure+arm*(.16*cos(kelvin*2.3)-.061*cos(aft*.87+kelvin*1.42)))*clamp(speed*.195,0.,1.55)*(wake_on?.659:1.);
 d.xz*=vec2(.828,.754)/max(1.,intensity.x*.694)*(.47+.53*smoothstep(2.,7.,beam+max(0.,abs(along)-9.)));
 vec2 q=p+d.xz;
 if(six_trains){
  for(int k=0;k<6;k++) d.y+=long_waves[k].w*sin(dot(q,long_waves[k].xy)+long_waves[k].z);
 }else{
  d.y+=dot(sin(vec2(dot(q,cross_k.xy),dot(q,cross_k.zw))+cross_state.xy),cross_state.zw);
 }
 if(wake_on){
  vec2 st=(q-wake_anchor)/128.+.5;
  if(max(abs(st.x-.5),abs(st.y-.5))<.5)d.y+=textureLod(wake_field,st,0.).r*.84;
 }
 return vec3(q.x,d.y,q.y);
}
void vertex(){
 float id=INSTANCE_CUSTOM.r*6.28318;
 pigment=INSTANCE_CUSTOM.g;
 vec2 p=VERTEX.xz+drift;
 vec2 to_hull=p-origin;
 float beam=dot(to_hull,vec2(-heading.y,heading.x)), along=dot(to_hull,heading);
 float wash=1.-smoothstep(.69,1.38,length(vec2(beam/3.8,along/11.)));
 p+=vec2(-heading.y,heading.x)*clamp(beam,-1.,1.)*wash*1.2;
 vec2 local=p-origin;
 vec2 idx=vec2(lower_edge(local.x),lower_edge(local.y));
 vec2 lo=vec2(edge_coord(idx.x),edge_coord(idx.y));
 vec2 hi=vec2(edge_coord(idx.x+1.),edge_coord(idx.y+1.));
 vec2 f=clamp((local-lo)/(hi-lo),vec2(0.),vec2(1.));
 vec2 eye=CAMERA_POSITION_WORLD.xz;
 vec3 a=ocean_point(origin+vec2(hi.x,lo.y),eye), b=ocean_point(origin+vec2(lo.x,hi.y),eye);
 bool upper=f.x+f.y>=1.;
 vec3 c=ocean_point(origin+(upper?hi:lo),eye);
 vec3 surf=a*(upper?1.-f.y:f.x)+b*(upper?1.-f.x:f.y)+c*abs(1.-f.x-f.y);
 vec3 n=normalize(cross(b-c,a-c)); if(n.y<0.) n=-n;
 // Rotor lift and subduction are tied to nav.time, not wall-clock TIME.
 float immersion=storm*(.035+.10*pow(.5+.5*sin(clock*.57+id),3.))+wash*.36;
 // Buoyant vesicles support the branch; the heavier lamina dips into
 // the interface rather than every exposed segment reading at one level.
 float tissue_dip=.007*smoothstep(.25,.48,COLOR.r)*(1.-smoothstep(.52,.8,COLOR.r));
 float height=VERTEX.y+.014-tissue_dip-immersion;
 VERTEX=surf+n*height;
 NORMAL=normalize(vec3(NORMAL.x+n.x*max(0.,NORMAL.y),NORMAL.y,NORMAL.z+n.z*max(0.,NORMAL.y)));
 submerged=clamp(.5-height*12.,0.,1.);
}
void fragment(){
 // Solid, wet, pigmented tissue. Linear reflectances: chlorophyll gives
 // olive in thicker blades; fucoxanthin makes the shorter tips amber.
 float age=clamp(COLOR.g*.74+pigment*.26,0.,1.);
 float wet=smoothstep(.12,.94,submerged);
 bool blade=COLOR.r>.25 && COLOR.r<.75;
 bool float_body=COLOR.r>.75;
 vec3 tissue=mix(vec3(.018,.046,.010),vec3(.091,.042,.010),age);
 vec3 amber=mix(vec3(.067,.106,.020),vec3(.169,.087,.021),age);
 vec3 pigment_rgb=tissue;
 float film=.385;
 BACKLIGHT=vec3(0.);
 if(blade){
  float axial=abs(UV.x-.5)*2.;
  float pixel=min(.50,fwidth(UV.x)*2.);
  float mid=1.-smoothstep(.032,.16+pixel,axial);
  mid*=smoothstep(.015,.17,UV.y)*(1.-smoothstep(.77,1.,UV.y));
  float thin=smoothstep(.28,1.,UV.y)*.28+axial*.19;
  // Small fertile pits, not painted bright vascular stripes. Filter out
  // subpixel pits as the camera retreats to avoid glittering windrows.
  vec2 uv=UV*vec2(3.1,11.)+vec2(age*7.4,pigment*5.8);
  vec2 cell=floor(uv),f=fract(uv);
  float h=fract(sin(dot(cell,vec2(23.37,61.19)))*4371.71);
  vec2 centre=vec2(.25+.5*h,.32+.36*fract(h*19.17));
  float dots=(1.-smoothstep(.08,.26,distance(f,centre)))
             *smoothstep(.34,.81,h)*(1.-smoothstep(.11,.55,max(fwidth(uv.x),fwidth(uv.y))));
  pigment_rgb=mix(tissue,amber,thin+.20*mid)*(1.-.18*dots);
  // Rib and glossy edge catch the sky; the crinkled lamina stays darker.
  film=.32+.11*(1.-mid)-.044*axial+.022*dots;
  BACKLIGHT=pigment_rgb*vec3(.34,.26,.11)*(.42+.58*thin);
 }else if(float_body){
  pigment_rgb=mix(tissue,amber,.28+.31*COLOR.b);
  film=.29;
 }else{
  // Stipes are stout pigmented fibres, not pale dry twigs.
  pigment_rgb=tissue*vec3(.78,.75,.70);
  film=.43;
 }
 // Ocean triangles themselves occlude submerged geometry. Only the wet
 // contact band here loses some red and specular contrast; no alpha sorting.
 ALBEDO=pigment_rgb*mix(vec3(1.),vec3(.78,.89,.91),wet)*mix(.92,1.02,COLOR.b);
 ROUGHNESS=max(.24,film-.037*wet);
 SPECULAR=mix(.31,.20,wet);
}
