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
  // Coordinates on the turned wheel are relative to the hub. Hands and
  // cuffs abrade the varnish on the rim and the tips of the spokes first.
  float radius=length(wood_pos.xy);
  float handling=smoothstep(.491,.592,radius)*(1.-smoothstep(.797,.82,radius))
                *(1.-smoothstep(.073,.118,abs(wood_pos.z)));
  float fibres=texture(wear,st*vec2(.67,3.36)).r-.651;
  float scuff=handling*clamp(.68+3.2*fibres+1.6*(rough-.65),.075,1.);
  vec3 a=dFdx(VERTEX);
  vec3 b=dFdy(VERTEX);
  vec2 u=dFdx(st);
  vec2 v=dFdy(st);
  vec3 t=cross(b,n)*u.x+cross(n,a)*v.x;
  vec3 r=cross(b,n)*u.y+cross(n,a)*v.y;
  n=normalize(n+(t*normal.x+r*normal.y)*(3.41-.94*scuff)*inversesqrt(max(.00000000000001,max(dot(t,t),dot(r,r)))));
  color*=clamp(.243+detail*vec3(3.107,4.479,7.436),vec3(.54),vec3(1.62));
  color*=1.+.78*fibres+scuff*vec3(.109,.198,.182);
  polish=.394+.131*scuff;
  gloss+=patina*.228-.044*scuff+.223*fibres;
 } else if(kind==2) {
  // Fine brushed bands and tarnished recesses, keeping the blackened
  // steel distinct from brass and patinated bronze.
  float scrape=texture(wear,st*vec2(7.15,1.37)).r-.65;
  float stain=smoothstep(.291,.409,patina+scrape*.71);
  float copper=smoothstep(.036,.118,paint.r);
  color=mix(color,vec3(.080,.092,.054),copper*(.12+.313*stain));
  color*=.987+scrape*.47;
  gloss+=.050+.094*stain+scrape*.337;
  reflected-=stain*.152;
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
