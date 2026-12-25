shader_type spatial;

render_mode skip_vertex_transform, unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
uniform float night=0.;

#include "res://shaders/swell.gdshaderinc"

uniform sampler3D swells : filter_linear, repeat_enable;
uniform sampler3D chop : filter_linear, repeat_enable;
uniform sampler3D ripples : filter_linear, repeat_enable;
uniform sampler3D normals_a : filter_linear, repeat_enable;
uniform sampler3D normals_b : filter_linear, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D opaque : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 phase;
uniform vec3 intensity;
uniform vec2 origin;
uniform vec2 heading;
uniform vec2 shift_a;
uniform vec2 shift_b;
uniform vec2 shift_c;
uniform vec3 to_sun;
uniform vec3 sun_color;
uniform vec3 wind;
uniform float clock;
uniform float storm;
uniform float strength;

varying flat vec4 plume;
varying flat vec3 light_tint;

// PCG hash for a stable, aperiodic distribution within each moving field.
uint scramble(uint x){
	uint v=x*747796405u+2891336453u;
	uint n=((v>>((v>>28u)+4u))^v)*277803737u;
	return (n>>22u)^n;
}
float random1(uint x){
	return float(scramble(x))*(1.0/4294967296.0);
}

// The field wraps in world coordinates. Crossfades start before each
// perimeter so no source jumps into view when the camera moves or turns.
float sample_crest(uint id, vec2 uv, vec3 eye, mat4 view, mat4 projection, inout vec3 view_pos, out vec4 weights, out vec3 luminance){
	float band=float(id%3u);
	// Divisors of the 1000 m floating-origin shift preserve source positions.
	float span=band<0.5?50.0:(band<1.5?125.0:250.0);
	vec2 seed=vec2(random1(id*5u),random1(id*5u+1u));
	vec2 r=mod(seed*span-eye.xz,span)-0.5*span;
	float dist=length(r);
	float fade=1.-smoothstep(0.343*span,0.474*span,dist);
	if(band>0.5) fade*=smoothstep(0.129*span,0.19*span,dist);
	if(fade<.001 || dist>140.) return 0.;
	vec2 p=eye.xz+r;
	vec3 v=(view*vec4(p.x,0.,p.y,1.)).xyz;
	// Conservative screen rejection before any texture fetch.
	if(v.z>12. || abs(v.x)>-v.z/abs(projection[0][0])+14. ||
		abs(v.y)>-v.z/abs(projection[1][1])+12.) return 0.;
	vec2 local=p-origin;
	float clearance=length(vec2(dot(local,heading)/12.,dot(local,vec2(-heading.y,heading.x))/3.9));
	if(clearance<1.) return 0.;
	fade*=smoothstep(1.,1.3,clearance);
	float k=random1(id*5u+2u);
	float q=random1(id*5u+3u);
	float life=mix(.50,1.08,k);
	float f=fract(clock/life+random1(id*5u+4u));
	float age=f*life;
	// Travel back in each FFT cascade by the same elapsed seconds. The
	// launch stays attached to the exact crest even after it rolls over.
	vec3 birth=phase-age/vec3(36.,12.44,4.97);
	vec3 large_uv=vec3((p+shift_a)/208.,birth.x);
	vec3 medium_uv=vec3((p+shift_b)/42.,birth.y);
	vec4 a=textureLod(swells,large_uv,0.);
	vec4 b=textureLod(chop,medium_uv,0.);
	vec4 c=dist<46.?textureLod(ripples,vec3((p+shift_c)/7.872,birth.z),0.):vec4(.5);
	float breaking=dot(vec3(a.w,b.w,c.w)-.5,vec3(.973,.88,.38));
	if(breaking<.075) return 0.;
	vec3 offset=(a.xyz-.5)*6.48*intensity.x+(b.xyz-.5)*1.736*intensity.y+
		(c.xyz-.5)*.318*intensity.z*(1.-smoothstep(26.,81.,dist));
	float crest=smoothstep(.035,.91,offset.y/intensity.x)*smoothstep(.075,.33,breaking);
	if(crest<.01) return 0.;
	float history=.54*textureLod(normals_a,large_uv,0.).a+
		.368*textureLod(normals_b,medium_uv,0.).a;
	float air=(history+1.19*breaking)*(.886+.533*storm);
	crest*=smoothstep(.425,1.04,air);
	if(crest<.005) return 0.;
	offset.xz*=vec2(.828,.754)/max(1.,intensity.x*.694);
	// Initially the airborne water shares the wave's velocity. It picks
	// up wind speed over time and separates into progressively wider wisps.
	float drag=(1.-exp(-3.2*age))/3.2;
	vec3 world=vec3(p.x,0.,p.y)+offset+wind*(.52*age-.335*drag);
	// A plume drifts with the slow orbital rise during its short lifetime.
 world.y+=swell_at(p+offset.xz).x;
 world.y+=(.24+.63*q)*4.*f*(1.-f)*crest;
	view_pos=(view*vec4(world,1.)).xyz;
	float d=length(view_pos);
	fade*=smoothstep(1.6,5.4,d)*(1.-smoothstep(115.,140.,d));
	if(fade<.001 || view_pos.z>-.5) return 0.;
	vec2 direction=(view*vec4(wind,0.)).xy;
	float speed=length(direction);
	vec2 axis=normalize(direction+vec2(.0001,0.)+vec2(-direction.y,direction.x)*(.24*k-.12));
	float scale=(.73+.32*band+.19*band*band)*(.62+.62*q+.56*f);
	vec2 size=scale*vec2(1.29+.086*speed,.72+.41*k);
	view_pos.xy+=mat2(axis,vec2(axis.y,-axis.x))*((uv-.5)*size);
	float envelope=smoothstep(0.,.17,f)*(1.-smoothstep(.39,1.,f));
	float opacity=crest*fade*envelope*strength*(.147+.066*band);
	weights=vec4(k+.048*f,q-.036*f,opacity,.29*scale);
	float forward=pow(max(0.,dot(normalize(world-eye),to_sun)),6.);
	luminance=mix(vec3(.42,.52,.61)+sun_color*(.39+.73*forward),vec3(.375,.486,.56),storm);
	return opacity;
}
void vertex(){
	vec3 view_pos=vec3(0.,0.,-1.);
	vec4 weights; vec3 light_value;
	float opacity=sample_crest(uint(INSTANCE_ID),UV,INV_VIEW_MATRIX[3].xyz,VIEW_MATRIX,PROJECTION_MATRIX,view_pos,weights,light_value);
	plume=weights; light_tint=light_value;
	// Degenerate triangles for inactive crests avoid all fragment work.
	VERTEX=opacity>.0007?view_pos:vec3(0.,0.,-1.);
}
void fragment(){
	vec2 p=UV*2.-1.;
	vec4 rough=texture(detail,UV*vec2(.051,.077)+plume.xy);
	vec4 fine=texture(detail,UV*vec2(.19,.24)-plume.yx+.018*rough.xy);
	// A ragged core spreads laterally downwind before dissolving into air.
	float density=rough.w*.62+fine.z*.38;
	vec2 curl=p+(.39*rough.xy+.14*fine.xy-.265);
	curl.y*=1.04-.25*p.x;
	float shape=(1.-smoothstep(.01,1.04,dot(curl,curl)))*smoothstep(.22,.70,density);
	shape*=1.-smoothstep(.70,1.,max(abs(p.x),abs(p.y)));
	float depth=textureLod(opaque,SCREEN_UV,0.).r;
	vec4 bg=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
	float edge=smoothstep(0.,plume.w,VERTEX.z-bg.z/max(bg.w,.000001));
	ALBEDO=light_tint*mix(vec3(1.),vec3(.094,.16,.239),night);
	ALPHA=shape*plume.z*edge;
}
