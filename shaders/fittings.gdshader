shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 paint : source_color;
uniform float metal;
uniform float finish;
uniform float damp;
uniform int kind;
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D veneer : source_color,filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pores : hint_normal,filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wood_pos;
void vertex() {
 wood_pos=VERTEX;
}
void fragment() {
 vec2 st=vec2(UV.y,UV.x)*vec2(.875,1.57);
 float rough=texture(wear,st+vec2(wood_pos.z*.25,wood_pos.x*.14)).r;
 float pock=texture(wear,st*6.331).r;
 float patina=(rough-.423)+.5*(pock-.5);
 vec3 color=paint.rgb;
 float polish=.0;
 float gloss=finish;
 vec3 n=faceforward(NORMAL,-VIEW,NORMAL);
 float reflected=metal;
 if(kind==1) {
  vec3 detail=texture(veneer,st).rgb;
  vec2 normal=texture(pores,st).xy-.5;
  vec3 a=dFdx(VERTEX);
  vec3 b=dFdy(VERTEX);
  vec2 u=dFdx(st);
  vec2 v=dFdy(st);
  vec3 t=cross(b,n)*u.x+cross(n,a)*v.x;
  vec3 r=cross(b,n)*u.y+cross(n,a)*v.y;
  n=normalize(n+(t*normal.x+r*normal.y)*3.12*inversesqrt(max(.00000000000001,max(dot(t,t),dot(r,r)))));
  color*=clamp(.309+detail*vec3(2.817,4.081,6.94),vec3(.53),vec3(1.716));
  polish=.42;
  gloss+=patina*.25;
 } else if(kind==2) {
  float scrape=texture(wear,st*vec2(5.15,1.3)).r;
  float stain=smoothstep(.144,.369,patina+(scrape-.51)*.34);
  color=mix(color,vec3(.109,.091,.043),stain*.412);
  gloss+=(patina+.39*(scrape-.5))*.316;
  reflected-=stain*.23;
 } else if(kind==3) {
  float phase=(UV.x-UV.y*.32)*185.;
  float fibres=sin(phase)*.185*(1.-smoothstep(.43,3.,fwidth(phase)));
  color*=.874+fibres+patina*.44;
 } else if(kind==4) {
  color*=.985+.52*patina;
  EMISSION=color*.206;
 }
 ALBEDO=max(vec3(.0),color*(1.-.184*damp));
 NORMAL=n;
 METALLIC=reflected;
 ROUGHNESS=clamp(gloss*(1.-.269*damp),.106,.904);
 CLEARCOAT=polish+damp*.19;
 CLEARCOAT_ROUGHNESS=.214;
}
