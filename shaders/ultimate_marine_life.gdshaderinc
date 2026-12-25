// A real, opaque, articulated 3D shoal rendered separately from the surface.
// rg = its world centre (XZ); b = metres across capture; a = depth below datum.
uniform vec4 marine_region=vec4(0.);
uniform float marine_visibility=0.;
uniform sampler2D marine_atlas : filter_linear, repeat_disable;
vec3 marine_transmission(vec3 water,vec3 world,vec3 normal,vec3 to_eye,float rough_weather){
 if(marine_visibility<.001 || marine_region.z<.01 || to_eye.y<=.015) return water;
 vec2 delta=world.xz-marine_region.xy;
 float depth=world.y+marine_region.w;
 if(depth<=.07 || max(abs(delta.x),abs(delta.y))>marine_region.z*.5+depth*1.4) return water;
 // Snell (air -> salt water). Lookup changes with camera angle AND the actual
 // local wave normal: apparent fish position is not painted on the wave crest.
 vec3 ray=refract(-to_eye,normal,1./1.339);
 if(ray.y>=-.06) return water;
 float travel=depth/-ray.y;
 vec2 uv=vec2(.5)+(delta+ray.xz*travel)/marine_region.z;
 if(any(lessThan(uv,vec2(0.))) || any(greaterThan(uv,vec2(1.)))) return water;
 vec4 fish=textureLod(marine_atlas,uv,0.);
 if(fish.a<=.004) return water;
 // Transparent clears and subpixel edges yield premultiplied coverage.
 vec3 pigment=clamp(fish.rgb/max(fish.a,.02),vec3(0.),vec3(.9));
#ifdef AURORA_WATER_OPTICS
 vec3 attenuation=aurora_submerged_contrast(depth,travel,to_sun.y,rough_weather,
     aurora_suspended_matter(world.xz,rough_weather,0.));
#else
 vec3 attenuation=exp(-travel*(vec3(.45,.16,.105)+rough_weather*vec3(.28)));
#endif
 float cover=fish.a*marine_visibility*(1.-smoothstep(.63,.98,rough_weather))*
             smoothstep(.015,.17,to_eye.y)*smoothstep(.07,.34,depth);
 return mix(water,pigment*vec3(.63,.87,.9),attenuation*cover);
}
