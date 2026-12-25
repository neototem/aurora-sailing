shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 window_size;
uniform float clock;
uniform float drift;
uniform float amount;
uniform float splash;
varying flat vec4 bead; // radius, eccentricity, trail length and transmission
varying flat vec3 shape;
varying vec2 surface;

float rand1(uint x){
	uint v=x*747796405u+2891336453u;
	uint n=((v>>((v>>28u)+4u))^v)*277803737u;
	return float((n>>22u)^n)*(1./4294967296.);
}

void vertex(){
	uint id=uint(INSTANCE_ID);
	bool run=(id%16u)==0u;
	bool large=run || (id%5u)==1u;
	float duration=(large?7.8:4.8)+rand1(id*61u)*6.7;
	float cycle=clock/duration+rand1(id*31u+1u);
	uint seed=id*113u+uint(floor(cycle))*7919u;
	float age=fract(cycle);
	float a=rand1(seed+7u);
	float b=rand1(seed+17u);
	float c=rand1(seed+23u);
	float d=rand1(seed+39u);
	// Favor the periphery, letting a few fine drops gather along the top.
	float margin=.014+.218*a*a;
	float side=b<.5?1.:-1.;
	vec2 pos=vec2(.5+side*(.5-margin),c-.025);
	if(run) pos.y=.018+.747*c;
	if(!run && d<.27) pos=vec2(c,.5+side*(.5-margin*.77));
	float radius=large?mix(.0055,.0122,d):mix(.0013,.0043,d*d);
	if(run) radius+=.00195;
	float eccentricity=1.+(run?.33:.15)*b;
	float wet=smoothstep(.006,.078,age)*(1.-smoothstep(.59,.975,age));
	radius*=.83+.17*wet;
	// Contact-line pinning alternates with short downhill slips. The
	// residual track thins and dries behind each larger moving bead.
	float slide=smoothstep(.13,.57,age)*.29+smoothstep(.41,.89,age)*.71;
	float fall=(run?.15+.18*a:radius*(large?4.:1.35))*slide;
	float lean=.058*drift+(c-.5)*.037;
	pos.y+=fall;
	pos.x+=(fall*lean+.19*radius*sin(13.*slide+37.*b))*window_size.y/window_size.x;
	float track=run?min(fall/radius,4.3+7.4*c)*smoothstep(.14,.32,age)*(1.-smoothstep(.63,.9,age)):0.;
	vec2 frame=abs(pos-.5)*2.;
	float edge=smoothstep(.50,.89,max(frame.x,frame.y));
	float opacity=wet*edge*amount*(large?.57:.35);
	if(!large && id%3u==2u) opacity*=.18+.82*splash;
	if(pos.y>1.13 || opacity<.002) radius=0.;
	vec2 p=vec2((UV.x-.5)*3.35,mix(-1.8-track,1.95,UV.y));
	surface=p;
	bead=vec4(radius,eccentricity,track,opacity);
	shape=vec3(lean,25.*a,large?1.:0.);
	VERTEX=pos*window_size+p*radius*window_size.y;
}

void fragment(){
	vec2 p=surface;
	float t=clamp(-p.y/max(.01,bead.z),0.,1.);
	p.x-=p.y*shape.x+.137*t*sin(shape.y+p.y*.71);
	// A meniscus bulges below its pinned edge. The curved surface bends
	// surrounding scenery. A small optical blur keeps it out of focus.
	vec2 cap=vec2(p.x*(1.-.065*p.y),p.y/bead.y);
	float r=length(cap);
	float softness=mix(.66,.435,shape.z);
	float bead_mask=1.-smoothstep(.64-softness*.36,1.+softness,r);
	float tail=(1.-smoothstep(.18,.53,abs(p.x)+t*.205))
		*smoothstep(.35,1.2,-p.y)*(1.-smoothstep(.5,1.,t))*smoothstep(.12,1.,bead.z);
	float mask=max(bead_mask,.62*tail);
	vec2 scale=vec2(SCREEN_PIXEL_SIZE.x/SCREEN_PIXEL_SIZE.y,1.)*bead.x;
	vec2 slope=mix(vec2(p.x*1.4,0.),cap,bead_mask);
	vec2 uv=SCREEN_UV-scale*(slope*1.54+vec2(0.,.18));
	vec2 blur=max(scale*.307,SCREEN_PIXEL_SIZE*.86);
	vec3 bent=texture(scene,uv).rgb*.28;
	bent+=(texture(scene,uv+blur*vec2(.88,.48)).rgb+
		texture(scene,uv+blur*vec2(-.88,-.48)).rgb+
		texture(scene,uv+blur*vec2(-.48,.88)).rgb+
		texture(scene,uv+blur*vec2(.48,-.88)).rgb)*.18;
	float ring=exp(-14.*(r-.76)*(r-.76));
	float sheen=exp(-6.7*dot(cap+vec2(.21,.42),cap+vec2(.21,.42)));
	float focus=exp(-12.*dot(cap-vec2(.07,.57),cap-vec2(.07,.57)));
	vec3 light=bent*(1.-.24*ring)+vec3(.18*sheen+.21*focus+.043*tail);
	COLOR=vec4(light,mask*bead.a);
}
