shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Each ring lives in a frame on a unit-length spinal column. Interpolate
// centres and tangents together so the dorsal surface stays smooth even
// as the tailstock bends through the highly curved top of a fluking dive.
uniform vec4 bone_q[16];
uniform vec3 bone_p[16];
uniform vec2 feather;
uniform float swim_clock;
uniform float sea_level;
uniform bool articulated = true;
varying vec3 coat;
varying vec3 world_point;

vec3 spin(vec4 q,vec3 v){
	return v+2.*cross(q.xyz,cross(q.xyz,v)+q.w*v);
}

void vertex(){
	coat=VERTEX;
	if(articulated){
		float z=VERTEX.z;
		if(UV.x>.0001){
			// Pectorals hinge around the shoulder, with different feather
			// angles on either side when the animal banks.
			float side=sign(VERTEX.x);
			float angle=side*(side<0.?feather.x:feather.y);
			float fold=smoothstep(.0,.241,UV.x);
			float c=cos(angle*fold);
			float s=sin(angle*fold);
			mat2 turn=mat2(vec2(c,s),vec2(-s,c));
			vec2 hinge=vec2(side*1.216,-.254);
			VERTEX.xy=hinge+turn*(VERTEX.xy-hinge);
			NORMAL.xy=turn*NORMAL.xy;
			z=mix(z,-1.886,fold);
		}
		float index=z+7.;
		int k=clamp(int(floor(index)),0,14);
		float f=index-float(k);
		vec4 q0=bone_q[k],q1=bone_q[k+1];
		vec4 frame=normalize(mix(q0,q1,f));
		vec3 tangent=vec3(0.,0.,1.);
		vec3 p=mix(bone_p[k],bone_p[k+1],f*f*(3.-2.*f));
		p+=f*(1.-f)*((1.-f)*spin(q0,tangent)-f*spin(q1,tangent));
		VERTEX=p+spin(frame,VERTEX-vec3(0.,0.,z));
		NORMAL=normalize(spin(frame,NORMAL));
	}
	world_point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float stipple(vec3 p){
	p=fract(p*vec3(.1077,.11369,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

// Object-space colour breakup avoids seams between the fins and torso.
float bloom(vec3 p){
	vec3 f=fract(p);
	f=f*f*(3.-2.*f);
	vec3 i=floor(p);
	vec3 x=vec3(1.,0.,0.);
	vec3 y=x.yxz;
	vec3 z=x.yzx;
	float a=mix(mix(stipple(i),stipple(i+x),f.x),mix(stipple(i+y),stipple(i+y+x),f.x),f.y);
	float b=mix(mix(stipple(i+z),stipple(i+z+x),f.x),mix(stipple(i+z+y),stipple(i+z+y+x),f.x),f.y);
	return mix(a,b,f.z);
}

void fragment(){
	vec3 painted=COLOR.rgb;
	float dusk=bloom(coat*vec3(8.5,7.2,5.17));
	float speck=bloom(coat*21.51);
	float fine=bloom(coat*vec3(55.,73.,27.));
	float mottle=.54*dusk+.33*speck+.13*fine;
	float calcareous=1.-smoothstep(.016,.04,abs(UV.y-.375));
	float pupil=1.-smoothstep(.012,.043,abs(UV.y-.50));
	float barnacle=max(0.,smoothstep(.736,.921,mottle)-pupil);
	float edge=1.-smoothstep(.021,.172,length(fwidth(coat)));
	// Long bands of smooth, draining water pick up the low sky.
	vec3 slip=vec3(coat.x*23.5,coat.y*2.1+swim_clock*1.73,coat.z*16.8);
	float film=bloom(slip);
	float air=smoothstep(-.48,.241,world_point.y-sea_level);
	float lightness=dot(painted,vec3(.26,.65,.09));
	painted*=.805+.416*mottle+.19*(fine-.5)*edge;
	painted+=vec3(.031,.043,.055)*barnacle*edge*(1.-lightness);
	float slick=air*mix(.61,1.,film);
	ALBEDO=painted;
	ROUGHNESS=clamp(.316-.092*slick+.104*(speck-.5)+.28*calcareous-.115*pupil,.092,.717);
	SPECULAR=.48;
	CLEARCOAT=(.36+.48*slick)*(1.-.867*calcareous);
	CLEARCOAT_ROUGHNESS=.209-.041*film;
	// Derivative bump: wet islands alter reflection at grazing angles.
	float height=.00092*mottle+.00054*film;
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 px=cross(dy,NORMAL),py=cross(NORMAL,dx);
	float area=dot(dx,px);
	vec3 delta=px*dFdx(height)+py*dFdy(height);
	NORMAL=normalize(NORMAL-sign(area)*delta*edge/max(1.e-7,abs(area)));
 #include "res://shaders/passage/capture.gdshaderinc"
}
