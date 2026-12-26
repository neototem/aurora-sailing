shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Radians at the lumbar joint, peduncle, flukes and arch of the back.
// Each animal has independent timing while the whole pod shares a material.
instance uniform vec4 spine = vec4(0.);
instance uniform vec4 posture = vec4(0.); // turn curvature, flipper angle, roll, recovery
instance uniform vec4 markings = vec4(.5,1.,1.,1.); // seed, colour, age, wetness
varying vec3 resting;
varying float cornea;

mat2 rotate_pair(float angle){
    float co=cos(angle);
    float si=sin(angle);
    return mat2(vec2(co,si),vec2(-si,co));
}

void vertex(){
    vec3 p=VERTEX;
    vec3 n=NORMAL;
    resting=p;
    cornea=UV.x;
    float z=p.z;
    float fin=1.-UV.y;

    // Temporarily streamline each flipper before breaking through the surface.
    float side=sign(p.x);
    float fold=fin*(posture.y+side*posture.z);
    mat2 flutter=rotate_pair(fold*side);
    vec2 root=vec2(.219*side,-.127);
    p.xy=root+flutter*(p.xy-root);
    n.xy=flutter*n.xy;
    mat2 sweep=rotate_pair(-side*posture.w*fin*.28);
    p.zx=vec2(-.413,root.x)+sweep*(p.zx-vec2(-.413,root.x));
    n.zx=sweep*n.zx;

    // Pitch the horizontal foil around its leading edge, then transform it
    // with its parent joints. The fluke tips flex slightly on a power stroke.
    float tip=smoothstep(.055,.38,abs(p.x))*smoothstep(1.07,1.35,z);
    mat2 foil=rotate_pair(spine.z*smoothstep(1.103,1.298,z)*(1.-.13*tip));
    vec2 centre=vec2(1.227,-.032);
    p.zy=centre+foil*(p.zy-centre);
    n.zy=foil*n.zy;

    mat2 stock=rotate_pair(spine.y*smoothstep(.536,1.038,z));
    centre=vec2(.762,-.01);
    p.zy=centre+stock*(p.zy-centre);
    n.zy=stock*n.zy;

    mat2 lumbar=rotate_pair(spine.x*smoothstep(-.116,.637,z));
    p.zy=lumbar*p.zy;
    n.zy=lumbar*n.zy;
    // A bend in plan lags a turn, while the beak points slightly inside it.
    float curvature=posture.x;
    mat2 in_plane=rotate_pair(curvature*(.897*smoothstep(-.128,1.16,z)-
                                              .241*(1.-smoothstep(-.98,-.31,z))));
    p.zx=in_plane*p.zx;
    n.zx=in_plane*n.zx;

    // Broad arc through the shoulders and tail in free flight. Rotating
    // centreline frames keeps the whole back and the dorsal continuous.
    float arc=spine.w;
    mat2 back=rotate_pair(-arc*z);
    float sy=p.y;
    p.y=back[0].y*z*.5 + back[1].y*sy;
    p.z+=(back[0].x-1.)*z*.334 + back[1].x*sy;
    n.zy=back*n.zy;
    VERTEX=p;
    NORMAL=n;
}

float fleck(vec3 p){
    p=fract(p*vec3(.1099,.1031,.1147));
    p+=dot(p,p.yxz+31.973);
    return fract((p.x+p.y)*p.z);
}
float marbling(vec3 p){
    vec3 c=floor(p), f=fract(p);
    f=f*f*(3.-2.*f);
    vec2 x=vec2(1.,0.);
    float a=mix(mix(fleck(c),fleck(c+x.xyy),f.x),
                mix(fleck(c+x.yxy),fleck(c+x.xxy),f.x),f.y);
    float b=mix(mix(fleck(c+x.yyx),fleck(c+x.xyx),f.x),
                mix(fleck(c+x.yxx),fleck(c+1.),f.x),f.y);
    return mix(a,b,f.z);
}

// Parallel healed rake marks on one flank. Only visible from up close.
float rake(vec2 p,float pixel){
    float along=p.x;
    float h=p.y+.142*along+.584*along*along;
    float span=1.-smoothstep(.055,.107,abs(along));
    float spacing=.0113;
    float delta=abs(h-clamp(round(h/spacing),-1.,1.)*spacing);
    float stripes=1.-smoothstep(.00054,.00189+pixel,delta);
    return stripes*span*(1.-smoothstep(.002,.016,pixel));
}

void fragment(){
    vec3 p=resting;
    float size=length(fwidth(p));
    float seed=markings.x;
    float patch=marbling(p*vec3(8.4,9.3,5.6)+seed*38.72);
    float speck=marbling(p*vec3(71.4,74.5,47.1)+seed*17.91);
    float texture_fade=1.-smoothstep(.013,.093,size);
    float oil=(speck-.5)*texture_fade;
    vec3 pigment=COLOR.rgb;
    float flanks=smoothstep(.101,.149,abs(p.x))*(1.-smoothstep(.19,.272,p.y));
    float age=markings.z;
    float mark=rake(vec2(p.z-.313+.326*seed,p.y-.043-.091*seed),size);
    float on_side=smoothstep(.011,.183,p.x*(seed<.5?1.:-1.));
    float spots=smoothstep(.722,.85,speck)*smoothstep(.347,.868,patch);
    pigment*=mix(1.,markings.y,1.-cornea);
    pigment*=1.+.182*(patch-.5)+.138*oil;
    pigment+=vec3(.09,.094,.10)*flanks*(.89*mark*on_side+spots*.28*texture_fade)*age;
    float eye=smoothstep(.14,.89,cornea);
    float wet=markings.w;
    // A small receiver bias keeps fine shadow bands off the curved flank
    // in the near cascade without detaching the silhouette from the sea.
    LIGHT_VERTEX=VERTEX+.0075*NORMAL;
    ALBEDO=pigment*vec3(.89,.84,.795);
    ROUGHNESS=mix(.296-.056*wet+.066*oil+.058*(patch-.5),.122,eye);
    SPECULAR=mix(.45,.539,eye);
    CLEARCOAT=mix(.279+.27*wet,.96,eye);
    CLEARCOAT_ROUGHNESS=mix(.193+.052*oil,.073,eye);
 #include "res://shaders/passage/capture.gdshaderinc"
}
