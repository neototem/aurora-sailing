// A real, opaque, articulated 3D shoal rendered separately from the surface.
// rg = its world centre (XZ); b = metres across capture; a = depth below datum.
uniform vec4 marine_region=vec4(0.);
uniform float marine_visibility=0.;
uniform sampler2D marine_atlas : filter_linear, repeat_disable;
// Pass the host's interpolated suspended-matter loading for identical optics
// across still water, breeze, wake and squall. -1 retains a standalone fallback.
vec3 marine_transmission_conditions(vec3 water,vec3 world,vec3 normal,vec3 to_eye,float rough_weather,float suspended,float nightness){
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
 // The small 3-D target stores display-encoded LDR RGB. Recover a straight
 // colour after filtering coverage, then decode ONCE into scene-linear light.
 // Without this step every back reads as a turquoise emissive cut-out.
 vec3 rgb=clamp(fish.rgb/max(fish.a,.02),vec3(0.),vec3(1.));
 vec3 pigment=mix(rgb/12.92,pow((rgb+.055)/1.055,vec3(2.4)),step(vec3(.04045),rgb));
#ifdef AURORA_WATER_OPTICS
 float particles=suspended;
 if(particles<0.) particles=aurora_suspended_matter(world.xz,rough_weather,0.);
#ifdef AURORA_WATER_OPTICS_LIT
 vec3 attenuation=aurora_submerged_contrast_lit(depth,travel,to_sun.y,rough_weather,particles,nightness);
#else
 vec3 attenuation=aurora_submerged_contrast(depth,travel,to_sun.y,rough_weather,particles);
#endif
#else
 vec3 attenuation=exp(-travel*(vec3(.45,.16,.105)+rough_weather*vec3(.28)));
#endif
 float cover=fish.a*marine_visibility*(1.-smoothstep(.63,.98,rough_weather))*
             smoothstep(.015,.17,to_eye.y)*smoothstep(.07,.34,depth);
 // A fish is a reflector, never a light source. The sky/ocean at night use
 // their own reduced illumination; don't inject daylight-coloured pigment.
#ifndef AURORA_WATER_OPTICS_LIT
 attenuation*=mix(vec3(1.),vec3(.010,.021,.041),clamp(nightness,0.,1.));
#endif
 return mix(water,pigment*vec3(.63,.87,.9),attenuation*cover);
}
vec3 marine_transmission_parcel(vec3 water,vec3 world,vec3 normal,vec3 to_eye,float rough_weather,float suspended){
 return marine_transmission_conditions(water,world,normal,to_eye,rough_weather,suspended,0.);
}
// Allows the school to ship on its own without modifying the host varyings.
vec3 marine_transmission(vec3 water,vec3 world,vec3 normal,vec3 to_eye,float rough_weather){
 return marine_transmission_parcel(water,world,normal,to_eye,rough_weather,-1.);
}
