shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// One indexed draw. Hinges in design metres start at the hand and work
// inward, so the shoulder carries the entire wrist through the power stroke.
instance uniform vec4 wing = vec4(.078, -.071, -.052, .0); // shoulder, elbow, wrist, sweep
instance uniform vec4 trim = vec4(0.); // asymmetry, washout, tip flex, tail
instance uniform vec4 gaze = vec4(0.); // pitch, yaw, roll compensation, rain
instance uniform float coverage = 1.;
varying vec3 bind_point;
varying flat float region;
varying float face_side;

mat2 swivel(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(vec2(c,s),vec2(-s,c));
}

void vertex(){
    float kind = UV2.x;
    bind_point = VERTEX;
    region = kind;
    face_side = UV2.y;
    if (kind > .5 && kind < 2.5) {
        float side = sign(VERTEX.x);
        float arm = abs(VERTEX.x);
        vec3 p = vec3(arm, VERTEX.yz);
        vec3 n = vec3(side*NORMAL.x, NORMAL.yz);
        // Distal washout varies across the downstroke. Loose primaries yield
        // further into the apparent wind than connective tissue at the elbow.
        float outboard = smoothstep(.5,1.61,arm);
        float pitch = trim.y*outboard + .62*side*trim.x;
        mat2 twist = swivel(pitch);
        p.yz = vec2(.043,-.030) + twist*(p.yz-vec2(.043,-.030));
        n.yz = twist*n.yz;
        float carpal = smoothstep(.894,1.086,arm);
        mat2 sweep = swivel(carpal*wing.w);
        p.xz = vec2(.987,-.09) + sweep*(p.xz-vec2(.987,-.09));
        n.xz = sweep*n.xz;
        mat2 tip = swivel(smoothstep(1.167,1.533,arm)*trim.z);
        p.xy = vec2(1.319,.042) + tip*(p.xy-vec2(1.319,.042));
        n.xy = tip*n.xy;
        mat2 wrist = swivel(carpal*(wing.z+side*trim.x*.52));
        p.xy = vec2(.986,.046) + wrist*(p.xy-vec2(.986,.046));
        n.xy = wrist*n.xy;
        mat2 elbow = swivel(smoothstep(.334,.552,arm)*wing.y);
        p.xy = vec2(.437,.048) + elbow*(p.xy-vec2(.437,.048));
        n.xy = elbow*n.xy;
        mat2 shoulder = swivel(smoothstep(.041,.121,arm)*(wing.x+side*trim.x));
        p.xy = vec2(.073,.051) + shoulder*(p.xy-vec2(.073,.051));
        n.xy = shoulder*n.xy;
        VERTEX = vec3(side*p.x,p.yz);
        NORMAL = normalize(vec3(side*n.x,n.yz));
    } else if (kind>2.5 && kind<3.5) {
        // The tail fan is an elevator; it opens slightly in steep banks.
        VERTEX.x *= 1.+.23*abs(gaze.z)*smoothstep(.235,.531,VERTEX.z);
        mat2 tail = swivel(-trim.w*smoothstep(.227,.324,VERTEX.z));
        VERTEX.yz = vec2(.025,.284)+tail*(VERTEX.yz-vec2(.025,.284));
        NORMAL.yz = tail*NORMAL.yz;
    } else if (VERTEX.z < -.152) {
        // A flexible neck stabilises the eye against the body's roll.
        float influence = 1.-smoothstep(-.323,-.152,VERTEX.z);
        vec3 pivot = vec3(0.,.070,-.322);
        vec3 p = VERTEX-pivot;
        mat2 roll=swivel(gaze.z*influence);
        mat2 nod=swivel(gaze.x*influence);
        mat2 aim=swivel(gaze.y*influence);
        p.xy=roll*p.xy;
        p.yz=nod*p.yz;
        p.xz=aim*p.xz;
        VERTEX=pivot+p;
        NORMAL.xy=roll*NORMAL.xy;
        NORMAL.yz=nod*NORMAL.yz;
        NORMAL.xz=aim*NORMAL.xz;
    }
}

float fleck(vec2 index){
    vec3 q=fract(vec3(index.xyx)*vec3(.1031,.0973,.1099));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}

void fragment(){
    if (coverage<1. && fleck(floor(FRAGCOORD.xy))>coverage) discard;
    vec3 n=faceforward(NORMAL,-VIEW,NORMAL);
    vec3 albedo=pow(max(COLOR.rgb,vec3(.001)),vec3(2.17));
    float radius=length(VERTEX);
    float fine=1.-smoothstep(2.,23.,radius);
    float wet=gaze.w;
    float gloss=.0;
    float rough=.83-.11*wet;
    float spec=.209;
    vec3 transmit=vec3(0.);
    if(region<.5){
        // Short contour feathers grow from the cheek to the nape and down
        // the back. Blur out the shafts as soon as they fall below a pixel.
        float a=atan(bind_point.y-.049,abs(bind_point.x)+.00001);
        vec2 comb=vec2(a*6.,bind_point.z*53.);
        float cell=floor(comb.y);
        float shade=fleck(vec2(floor(comb.x*2.),cell));
        float strand=a*244.+sin(comb.y*2.5)*.81+cell*3.;
        float aa=1.-smoothstep(.35,2.6,fwidth(strand));
        albedo*=.793+fine*(.087*(shade-.5)+.063*sin(strand)*aa);
        vec2 eye=bind_point.zy-vec2(-.402,.104);
        float back=smoothstep(-.003,.041,eye.x);
        eye.y-=.007*back;
        float rim=length(eye/vec2(.019+.021*back,.013-.006*back));
        float dark=(1.-smoothstep(.6,1.24,rim+.12*sin(strand)*aa+.16*shade))*smoothstep(.03,.048,abs(bind_point.x));
        vec3 soot=vec3(.029,.024,.023)*(.86+.36*shade);
        albedo=mix(albedo,soot,dark);
        albedo*=1.-.33*(1.-smoothstep(.7,1.74,rim));
        // An amber cast on the hindneck and a little cool down on the throat.
        albedo*=mix(vec3(1.),vec3(1.,.974,.91),smoothstep(.065,.151,bind_point.y)*smoothstep(-.401,-.284,bind_point.z));
    } else if(region<3.5) {
        if(region>1.5){
            // Feather vanes carry a tapered rachis and chevrons of barbs.
            vec2 vane=UV;
            float axis=vane.x-.45;
            float w=max(fwidth(axis),.003);
            float quill=1.-smoothstep(.019-.015*vane.y,.021+w,abs(axis));
            float fine_lines=200.*vane.y-54.*abs(axis)+sin(vane.y*11.+axis)*.9;
            float texture_fade=1.-smoothstep(.41,3.0,fwidth(fine_lines));
            float barb=sin(fine_lines)*.067+sin(fine_lines*1.51+.67)*.041;
            float edge=1.-smoothstep(.018,.058+w,min(vane.x,1.-vane.x));
            float edge_fade=1.-smoothstep(.12,.54,w);
            albedo*=1.+fine*(texture_fade*barb+edge_fade*(.09*quill-.18*edge));
            albedo+=vec3(.012,.009,.005)*fine*quill*edge_fade;
            rough-=quill*.15*edge_fade;
        }
        // Sunlit white flight feathers transmit a little warm light.
        transmit=albedo*vec3(.206,.180,.142)*(.67+.33*abs(face_side));
        albedo*=.81;
        gloss=.054*wet;
    } else if(region<4.5 || (region>5.5 && region<6.5)) {
        spec=.32;
        rough=.38-.095*wet;
        gloss=.068+.18*wet;
        float plate=bind_point.y-.065-.062*(bind_point.z+.54);
        float line=1.-smoothstep(.00024,.0008+fwidth(plate),abs(plate));
        if (bind_point.z<-.4) albedo*=.88-.13*line*smoothstep(-.609,-.571,bind_point.z);
    } else if((region>4.5 && region<5.5) || (region>6.5 && region<7.5)) {
        spec=.76;
        rough=.104;
        gloss=.84;
    } else {
        rough=.51;
        spec=.31;
    }
    NORMAL=n;
    ALBEDO=albedo;
    BACKLIGHT=transmit;
    ROUGHNESS=rough;
    SPECULAR=spec;
    CLEARCOAT=gloss;
    CLEARCOAT_ROUGHNESS=.27;
}
