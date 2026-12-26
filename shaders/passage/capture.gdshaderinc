// Linear orthographic exposure for the refraction pass only. Encode altitude,
// skin lightness and the up-facing fraction of the actual articulated mesh.
if(CAMERA_VISIBLE_LAYERS==8u){
 vec3 skin_point=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
 float level=clamp(.5+skin_point.y*(1./22.),.002,.998);
 float dorsal=(mat3(INV_VIEW_MATRIX)*NORMAL).y*.5+.5;
 float tint=dot(ALBEDO,vec3(.22,.70,.08));
 EMISSION=vec3(level,sqrt(max(0.,tint)),clamp(dorsal,0.,1.));
 ALBEDO=vec3(0.);
 SPECULAR=0.;
 CLEARCOAT=0.;
 ROUGHNESS=1.;
}
