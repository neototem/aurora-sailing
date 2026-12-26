shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_never, ambient_light_disabled, specular_disabled, blend_mix;
uniform vec3 source_speed;
uniform vec3 air;
uniform vec3 sheen;
uniform float age;
uniform float size_m;
uniform float scatter_seed;
varying float density;
varying float fine;
varying vec3 hash_cell;
uniform sampler2D foam : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_capture : hint_depth_texture, filter_nearest, repeat_disable;
void vertex(){
 vec4 s=fract(INSTANCE_CUSTOM+vec4(.717,.189,.931,.551)*scatter_seed);
 float angle=s.x*6.283185;
 vec2 rad=vec2(cos(angle),sin(angle));
 float mass=s.y*s.y;
 float t=age-fract(17.29*s.z+18.73*s.y)*min(.244,.096*size_m);
 float spread=.46+.79*s.w;
 float energy=sqrt(size_m);
 float lift=energy*(.86+3.59*s.z)*clamp(.74+.046*abs(source_speed.y),.74,1.16);
 float sideways=energy*(.41+1.97*s.w);
 float incoming=source_speed.y<0.?1.:.58;
 vec3 u=vec3(rad.x*sideways,lift,rad.y*sideways)*incoming;
 u.xz+=source_speed.xz*(.151+.166*s.w);
 // v' = k (wind - v) - g. Large droplets keep their momentum,
 // suspended spray is caught up by the crosswind sooner.
 float drag=.19+mass*1.73;
 vec3 terminal=air*.54-vec3(0.,9.81/drag,0.);
 vec3 v=terminal+(u-terminal)*exp(-drag*t);
 vec3 p=terminal*t+(u-terminal)*((1.-exp(-drag*t))/drag);
 p.xz+=rad*size_m*.32*spread;
 p.y+=.018;
 float lifetime=clamp(.29+lift*.22+.18*mass,.38,2.7);
 float f=clamp(t/lifetime,0.,1.);
 float vanish=(1.-smoothstep(.51,1.,f))*smoothstep(.0,.035,t);
 density=vanish*smoothstep(-.29,.065,p.y);
 fine=mass;
 vec3 center=(VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz+p,1.)).xyz;
 vec3 projected=mat3(VIEW_MATRIX)*v;
 vec2 along=normalize(projected.xy+vec2(.0001,.0001));
 vec2 right=vec2(along.y,-along.x);
 float pixel=max(.0001,-center.z*2./(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y));
 float spray=smoothstep(.41,.77,mass);
 float vapor=smoothstep(.78,.84,mass);
 float width=(.0018+.0062*s.w*s.w+.011*spray+.27*vapor*(.38+f))*energy;
 float radius=max(width,.813*pixel);
 density*=min(1.,width/radius)*mix(.76,.43,spray)*mix(1.,.079,vapor)*smoothstep(.3,1.65,-center.z);
 float extent=radius+min(.092,length(projected.xy)*(.0048+.008*spray))+.017*spray;
 if(density<.00085){radius=0.;extent=0.;}
 VERTEX=center+vec3(VERTEX.x*right*radius+VERTEX.y*along*extent,0.);
 hash_cell=s.xyz;
}
void fragment(){
 vec2 st=UV*2.-1.;
 float r2=dot(st,st);
 float froth=1.-smoothstep(.06,.93,r2);
 if(fine>.51){
  vec4 grain=texture(foam,UV*.29+hash_cell.xy+vec2(0.,age*.015));
  float clouds=texture(foam,UV*.67-hash_cell.yz).r;
  float filaments=texture(foam,UV*vec2(.24,.096)+hash_cell.xz).r;
  float detail=grain.b*.36+clouds*.29+filaments*.35;
  froth*=smoothstep(.362,.63,detail+.065-.127*r2);
  float background=textureLod(depth_capture,SCREEN_UV,0.).r;
  vec4 z=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,mix(CLIP_SPACE_FAR,1.,background),1.);
  froth*=smoothstep(.0,.124,VERTEX.z-z.z/max(z.w,.000001));
 }
 ALBEDO=vec3(1.);
 EMISSION=sheen*(.281+.15*hash_cell.z);
 ALPHA=density*froth;
}
void light(){
 if(LIGHT_IS_DIRECTIONAL){
  float fwd=pow(max(0.,dot(-VIEW,LIGHT)),6.);
  DIFFUSE_LIGHT+=min(vec3(1.),LIGHT_COLOR*.084)*(.41+.51*fwd)*ATTENUATION;
 }
}
