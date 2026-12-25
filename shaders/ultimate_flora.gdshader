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
 float height=VERTEX.y+.018-immersion;
 VERTEX=surf+n*height;
 NORMAL=normalize(vec3(NORMAL.x+n.x*max(0.,NORMAL.y),NORMAL.y,NORMAL.z+n.z*max(0.,NORMAL.y)));
 submerged=clamp(.5-height*12.,0.,1.);
}
void fragment(){
 float age=clamp(COLOR.g*.76+pigment*.24,0.,1.);
 vec3 olive=mix(vec3(.064,.095,.020),vec3(.215,.12,.032),age);
 vec3 tip=mix(vec3(.19,.235,.048),vec3(.39,.249,.059),age);
 bool blade=COLOR.r>.25 && COLOR.r<.75;
 float mid=exp(-abs(UV.x-.5)*24.);
 float lateral=abs(UV.x-.5)*2.;
 float veins=.5+.5*cos(39.*UV.y-7.*lateral);
 float pattern=blade?(.09+.36*UV.y+.38*mid+.15*veins*(1.-lateral)):.20;
 // Small scattered cryptostomata tint the blade without punching alpha holes.
 vec2 cell=floor(UV*vec2(5.,17.));
 float seed=fract(sin(dot(cell,vec2(27.71,54.17))+age)*394.31);
 vec2 spot=fract(UV*vec2(5.,17.))-.5;
 if(blade) pattern-=.15*step(.78,seed)*(1.-smoothstep(.06,.19,length(spot)));
 // Glassy rounded bladders differ from fibrous stipes and folded blades.
 if(COLOR.r>.75) pattern=.72+.20*COLOR.b;
 ALBEDO=mix(olive,tip,pattern)*mix(1.03,.83,submerged)*mix(.87,1.03,COLOR.b);
 ROUGHNESS=mix(blade?.38:.31,.24,submerged);
 SPECULAR=.54;
 BACKLIGHT=blade?ALBEDO*.32:vec3(0.);
}
