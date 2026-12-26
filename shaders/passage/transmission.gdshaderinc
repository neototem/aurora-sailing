// Oblique atlas of the swimming bodies. Refine the path using the sampled
// depth of the skin rather than a plane through the animal's centre.
uniform sampler2D fauna_atlas : filter_linear, repeat_disable;
uniform vec4 fauna_region=vec4(0.);
uniform vec4 fauna_axis_x=vec4(0.);
uniform vec3 fauna_axis_y=vec3(0.);
vec4 fauna_sample(vec2 coord){
 if(max(abs(coord.x-.5),abs(coord.y-.5))>.498) return vec4(0.);
 vec4 value=textureLod(fauna_atlas,coord,0.);
 vec3 encoded=clamp(value.rgb/max(.003,value.a),vec3(0.),vec3(1.));
 vec3 data=mix(encoded/12.92,pow((encoded+.055)/1.055,vec3(2.4)),step(vec3(.04045),encoded));
 return vec4(22.*(data.r-.5),data.g*data.g,data.b,value.a);
}
vec3 fauna_transmission(vec3 sea_color,vec3 pos,vec3 n,vec3 view_dir,float particle,float caustic){
 if(fauna_region.w<.001 || view_dir.y<=.008) return sea_color;
 vec3 delta=pos-vec3(fauna_region.x,0.,fauna_region.y);
 if(max(abs(delta.x),abs(delta.z))>fauna_region.z*.74+9.) return sea_color;
 vec3 ray=refract(-view_dir,n,1./1.339);
 if(ray.y>=-.18) return sea_color;
 vec2 axes=vec2(dot(delta,fauna_axis_x.xyz),dot(delta,fauna_axis_y));
 vec2 slope=vec2(dot(ray,fauna_axis_x.xyz),dot(ray,fauna_axis_y))/(-ray.y);
 slope*=min(1.,.21/max(.001,length(slope)));
 float z0=max(.05,pos.y-fauna_axis_x.w);
 vec2 coord=vec2(.5)+(axes+slope*z0)/fauna_region.z;
 vec4 source=fauna_sample(coord);
 if(source.a<.01) return sea_color;
 float z1=max(.0,pos.y-source.x);
 vec4 hit=fauna_sample(vec2(.5)+(axes+slope*z1)/fauna_region.z);
 float depth_m=pos.y-hit.x;
 if(depth_m<-.12 || hit.w<.01) return sea_color;
 float distance_m=max(.0,depth_m)/(-ray.y);
 vec3 trans=aurora_submerged_contrast_lit(max(.0,depth_m),distance_m,to_sun.y,storm,particle,night);
 float contact=smoothstep(-.11,.12,depth_m);
 float visible=hit.a*fauna_region.w*contact*smoothstep(.009,.129,view_dir.y);
 float shafts=.85+.67*smoothstep(.42,.81,caustic)*hit.z*(1.-storm);
 float wash_light=(.46+1.56*hit.z*hit.z)*(.51+.49*light_visibility);
 vec3 skin_color=hit.y*vec3(.525,1.12,1.32)*wash_light*shafts;
 skin_color+=vec3(.003,.061,.069)*(.4+hit.z*.54)*smoothstep(.0,1.3,distance_m);
 return mix(sea_color,skin_color,clamp(visible*trans,vec3(0.),vec3(.98)));
}
