shader_type spatial;
render_mode cull_disabled, depth_draw_never, ambient_light_disabled, specular_disabled, blend_mix;

// Strips along the cavity edge eject at different speeds. Stretch the
// same parcel field with the lip to form fingers and perforations.
uniform sampler2D foam : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_capture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 source_speed;
uniform vec3 air;
uniform vec3 sheen;
uniform float scatter_seed;
uniform float age;
uniform float size_m;
uniform float heave = 0.;
varying vec2 patch_coord;
varying float veil;
varying float runout;
varying float height_fraction;
varying float light_side;

void vertex(){
 float phase=scatter_seed*17.37;
 float theta=6.2831853*UV.x;
 vec2 dir=vec2(cos(theta),sin(theta));
 vec2 fwd=normalize(source_speed.xz+vec2(.0001));
 vec2 outflow=vec2(-fwd.y,fwd.x);
 float entry=1.-step(0.,source_speed.y);
 float k=sqrt(size_m);
 float impact=mix(.55,1.,entry)*clamp(.68+.063*abs(source_speed.y),.68,1.16);
 float v=UV.y;
 float roll=sin(3.*theta+phase)+.65*cos(5.*theta-phase*.82);
 float spikes=sin(11.*theta+phase*.74)+.74*cos(17.*theta+phase)+.50*sin(39.*theta-phase*.69);
 float crest=.75+.164*roll+.129*spikes+.28*dir.y*dir.y;
 float t=max(.0,age-.021*k*(1.+roll*.39));
 float up=3.50*k*impact*clamp(crest,.27,1.35);
 float flight=clamp(t*9.81/max(1.35,2.*up),0.,1.);
 float lip=max(.0,t*(up-4.905*t));
 float a=smoothstep(.0,.042*k,t)*(1.-smoothstep(.29,.96,flight));
 float narrow=1.-smoothstep(.36,.97,flight);
 float h=mix(-.37*size_m+heave,lip,v)+.032*size_m*v;
 float large=smoothstep(1.65,4.7,size_m);
 float radial=size_m*(.18+.025*roll+.012*spikes)+
   t*k*(.58+.91*v*v)*(.96+.193*roll+.058*spikes);
 vec2 xz=(fwd*dir.x*(1.+large*.33)+outflow*dir.y*(.87+.32*v+large*.36))*radial;
 xz+=source_speed.xz*(t*(.104+.18*v))+.061*air.xz*t*t*v;
 xz+=dir*(.041*sin(19.*theta+v*8.+phase))*v*k;
 xz+=outflow*k*v*(.117*sin(7.*theta+v*5.+phase)+.066*cos(13.*theta+7.*v+phase));
 VERTEX=vec3(xz.x,h,xz.y);
 patch_coord=dir*vec2(1.15,.91)+vec2(.066*v+.028*t,v*.67)+phase*.1;
 // Bulk sheets rapidly atomise after the first upward surge, even
 // though some ballistic drops can stay aloft for two seconds.
 float breakoff=1.-smoothstep(.21,.567,t/k);
 veil=breakoff*a*(.193+.191*narrow)*(1.-large*.42)*clamp(.92+.16*roll+.107*spikes,.21,1.22);
 runout=flight;
 height_fraction=v;
 light_side=.72+.25*dir.y+.09*roll;
}
void fragment(){
 vec2 st=patch_coord;
 vec4 a=texture(foam,st*.21);
 vec4 b=texture(foam,st*.69+.06*a.xy);
 vec4 c=texture(foam,st*2.27+.044*b.zy);
 float noise=.37*a.a+.36*b.r+.27*c.b;
 float cut=.438+.11*height_fraction*height_fraction+.154*runout;
 float holes=smoothstep(cut-.067,cut+.067,noise);
 float rim=smoothstep(.66,1.,height_fraction);
 float mist=smoothstep(.18,.60,noise)*.094*(1.-rim);
 float lace=mix(holes,mist,.07+.39*runout)*(1.-rim)*smoothstep(.02,.32,height_fraction);
 float d=textureLod(depth_capture,SCREEN_UV,0.).r;
 vec4 z=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,mix(CLIP_SPACE_FAR,1.,d),1.);
 float blend=smoothstep(.0,.09,VERTEX.z-z.z/max(.000001,z.w));
 ALBEDO=vec3(.84,.93,.99);
 EMISSION=sheen*(.23+.32*noise)*light_side;
 ALPHA=clamp(blend*veil*lace*smoothstep(.23,1.27,-VERTEX.z),.0,.72);
}
void light(){
 if(LIGHT_IS_DIRECTIONAL){
  float forward=pow(max(0.,dot(-VIEW,LIGHT)),5.);
  DIFFUSE_LIGHT+=min(vec3(1.),LIGHT_COLOR*.098)*(.376+.54*forward)*ATTENUATION;
 }
}
