shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 stock;
varying vec3 face;
void vertex() {
	stock=VERTEX;
	face=abs(NORMAL);
}
void fragment() {
	// A metre of timber has the same grain scale on roof, boards and lining.
	// Run timber fore-and-aft except on transverse end grain. Local texture
	// coordinates stay fixed to a cover rotating around its own hinge.
	vec2 st = face.z>max(face.x,face.y) ? vec2(stock.x,stock.y) :
		vec2(stock.z,face.y>face.x ? stock.x : stock.y);
	st*=vec2(.68,2.17);
	vec3 detail=texture(grain,st).rgb;
	float pore=texture(wear,st).r;
	vec3 timber=clamp(vec3(.51)+detail*vec3(2.45,3.41,4.88),vec3(.64),vec3(1.48));
	ALBEDO=COLOR.rgb*timber;
	ROUGHNESS=clamp(.52+.29*pore,.48,.89);
}
