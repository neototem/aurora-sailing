shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, skip_vertex_transform, depth_draw_never, fog_disabled;

// Two short, offset jets at the blowholes become a single cloud of spray.
// Each sample retains some forward velocity before the wind takes over.
uniform vec3 aperture;
uniform vec3 motion;
uniform vec3 breeze;
uniform vec3 cross_axis;
uniform vec3 surge;
uniform vec3 illumination;
uniform float age;
uniform float gain=1.;
uniform float variation;
uniform sampler2D opaque : hint_depth_texture, filter_nearest, repeat_disable;
varying flat vec4 plume;
varying flat vec2 eddy;

float hash(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1097,.1077,.0948));
	v+=dot(v,v.zyx+32.41);
	return fract(v.x*(v.y+v.z));
}

float mist(vec2 p){
	vec2 cell=floor(p);
	vec2 q=fract(p);
	q=q*q*(3.-2.*q);
	return mix(mix(hash(cell),hash(cell+vec2(1.,0.)),q.x),
	           mix(hash(cell+vec2(0.,1.)),hash(cell+vec2(1.)),q.x),q.y);
}

void vertex(){
	vec4 rnd=INSTANCE_CUSTOM;
	float sign_x=rnd.y>.5?1.:-1.;
	float scatter=fract(rnd.y*2.);
	float offset=.625*rnd.x;
	float t=max(.0,age-offset);
	float life=.89+1.77*rnd.z+.21*rnd.w;
	float size=.109+.27*rnd.z;
	float lift=12.47*(.73+.31*rnd.w)*(.89+.17*sin(4.21*rnd.x));
	float distance_up=(1.-exp(-2.09*t))/2.09;
	float burst=(1.-exp(-3.43*t))/3.43;
	vec3 p=aperture+motion*(offset+.79*burst);
	vec3 fan=cross_axis*sign_x*(.135+distance_up*(1.87*scatter+.41));
	fan+=surge*distance_up*(1.73-2.88*rnd.z);
	p+=fan+breeze*(t-.84*distance_up)*(.13+.27*rnd.w);
	p.y+=lift*distance_up*gain-(.13+.58*scatter)*t*t;
	float radius=size+t*(.461+.54*rnd.w);
	vec3 v=(VIEW_MATRIX*vec4(p,1.)).xyz;
	float softness=smoothstep(.0,.23,t);
	float a=(1.-smoothstep(life*.15,life,t))*smoothstep(.0,.042,t);
	a*=mix(.181,.049,softness)*(.69+.47*rnd.x);
	vec2 ellipse=vec2(radius*.87,radius*(1.1+.82*(1.-softness)));
	v.xy+=ellipse*(UV*2.-1.);
	plume=vec4(rnd.xy*7.82+variation,a,radius);
	eddy=vec2(.248,-.285)*t+11.41*rnd.zw;
	VERTEX=a>.0001?v:vec3(.0,.0,-1.);
}

void fragment(){
	vec2 r=UV*2.-1.;
	float broad=mist(r*2.37+plume.xy);
	float fine=mist(r*6.71+eddy);
	float opacity=(1.-smoothstep(.04,1.,dot(r,r)))*(.18+.82*broad)*(.32+.68*fine);
	float depth=textureLod(opaque,SCREEN_UV,0.).r;
	vec4 bg=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
	float contact=smoothstep(.0,.39*plume.w,VERTEX.z-bg.z/max(.000001,bg.w));
	ALBEDO=illumination*(.827+.284*broad);
	ALPHA=opacity*plume.z*contact;
}
