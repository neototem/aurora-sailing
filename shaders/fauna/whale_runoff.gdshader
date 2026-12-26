shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, skip_vertex_transform, depth_draw_never;

// The first 30 strips make a breaking curtain from the curved fluke.
// The rest are ballistic droplets, each launched from the same rim.
uniform vec3 trailing[30];
uniform vec3 speed[30];
uniform float age;
uniform float flow;
uniform vec3 wind;
uniform vec3 tint;
varying vec2 stripe;
varying float volume;
varying flat vec3 seed;

float ripple(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1097,.1077,.0948));
	v+=dot(v,v.zyx+32.41);
	return fract(v.x*(v.y+v.z));
}

float water(vec2 p){
	vec2 cell=floor(p);
	vec2 q=fract(p);
	q=q*q*(3.-2.*q);
	return mix(mix(ripple(cell),ripple(cell+vec2(1.,0.)),q.x),
	           mix(ripple(cell+vec2(0.,1.)),ripple(cell+vec2(1.)),q.x),q.y);
}

void vertex(){
	vec4 rnd=INSTANCE_CUSTOM;
	bool spray=INSTANCE_ID>=30;
	int k=INSTANCE_ID%30;
	float cycle=fract(age*(1.51+.671*rnd.x)+rnd.y);
	float s=spray?cycle:UV.y;
	float t=s*mix(.478,.836,rnd.x);
	float wave=age*(11.+6.*rnd.y)+rnd.z*27.52;
	float bead=sin(wave-13.*s);
	vec3 p=trailing[k]-speed[k]*t*(.132+.28*t);
	p+=wind*t*t*.039;
	p.y-=.82*t+4.905*t*t;
	vec3 v=(VIEW_MATRIX*vec4(p,1.)).xyz;
	stripe=vec2(UV.x,8.5*s-wave*.54);
	seed=vec3(rnd.zw,spray?1.:0.);
	if(spray){
		float radius=.0046+.011*rnd.z;
		v.xy+=vec2(radius,radius*(2.1+4.1*t))*(UV*2.-1.);
		v.xy+=vec2(rnd.w-.5,rnd.z-.5)*(.081+1.71*t);
		volume=flow*(.261+.48*rnd.y)*smoothstep(.0,.152,s)*(1.-smoothstep(.73,1.,s));
	}else{
		float width=(.185+.182*rnd.z)*(.938+.149*bead);
		v.x+=width*(UV.x-.5)+(.023+.164*t)*sin(8.9*t+rnd.w*22.);
		volume=flow*(.151+.11*bead+.135*rnd.y);
	}
	VERTEX=v;
}

void fragment(){
	vec2 xy=UV*2.-1.;
	if(seed.z>.5){
		ALBEDO=tint*(.94+.57*seed.y);
		ALPHA=volume*(1.-smoothstep(.21,1.,dot(xy,xy)));
	}else{
		vec2 uv=vec2(stripe.x*3.94,stripe.y*.85)+seed.xy*39.7;
		float swash=water(uv);
		float runoff=water(uv*vec2(3.52,1.81)+swash);
		float edge=abs(xy.x+.137*(swash-.5));
		float streak=smoothstep(.31,.71,.51*runoff+.49*swash);
		float glint=smoothstep(.68,.919,runoff);
		float fade=(1.-smoothstep(.57,1.,edge))*(1.-smoothstep(.18,.93,UV.y));
		ALBEDO=tint*vec3(.665,.828,.913)*(.497+.554*streak+.649*glint);
		ALPHA=volume*fade*(.065+.767*streak+.457*glint);
	}
}
