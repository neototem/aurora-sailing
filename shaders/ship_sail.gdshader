shader_type spatial;
render_mode cull_disabled;

// Corners are in rig space. Gaff sails are reefed at the foot. The other
// sails are triangular, with two coincident vertices at the head.
uniform vec3 tack;
uniform vec3 clew;
uniform vec3 throat;
uniform vec3 peak;
uniform float belly = 1.0;
uniform float cloth = 1.0;
uniform float side = -1.0;
uniform float storm = 0.;
uniform float sim_time = 0.;
uniform float seed = 0.;
uniform float panels = 9.;
uniform int sail_type = 0;
uniform sampler2D flax : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fuzz : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 fabric_m;
varying float reef_bundle;
varying vec3 transmission;

// The travelling pressure wave falls to zero on spars and stays. The
// maximum draft is forward of mid-chord, with a small twist at the leech.
vec3 sail_point(vec2 uv) {
    float u = uv.x;
    float v = uv.y;
    float t = sim_time+seed;
    float su = sin(PI*u);
    float sv = sin(PI*v);
    float loose = 1.-abs(side);
    float tension = abs(side)*cloth;
    float gust = sin(1.74*t-2.7*v+sin(.711*t))+.39*sin(3.13*t-3.98*u+v);
    float reach = sail_type == 0 ? 1. : 1.-v;
    vec3 p = mix(mix(tack,clew,u),mix(throat,peak,u),v);

    float airfoil = su*(1.+.218*cos(PI*u));
    float pressure = (.942+.048*gust)*airfoil*sv;
    float edge = sv*u*u;
    float leech = sin(12.7*v-4.72*t+1.39*u)+.41*sin(25.*v-7.86*t);
    float ripple = sin(19.9*u-6.5*t+v*4.73)+.32*sin(31.3*u+2.37*v-9.4*t);
    float mid = sin(9.6*v-3.1*t-5.6*u)+.46*sin(16.*v-2.78*t-7.3*u);
    float wrinkle = (1.-su)*sin(32.2*v-4.1*t+7.33*u)+.39*sin(54.*v-16.*u+3.4*t);
    float scallop = .0073*cos(TAU*u*panels);
    float twist = .233*edge*(.37+.63*v);
    float flying = (.042+.045*storm+.112*loose)*edge*leech;
    float flap = sv*su*(ripple*(.009+.077*loose+.014*storm)+.037*mid);
    float rumple = .021*sv*wrinkle*u+.022*su*(1.-sv)*sin(PI*3.*v)*ripple;

    p.x += reach*cloth*(belly*side*(pressure+twist-scallop*sv) + flying+flap+rumple);
    p.z -= cloth*reach*(.177*edge+(.098+.145*tension)*su*sv);
    if(sail_type == 0) {
        // Folded canvas accumulates between the boom and the working sail.
        float stack = (1.-smoothstep(.04,.96,cloth));
        float fold = min(1.,v*max(1.,cloth*13.));
        float band = sin(PI*fold)*su;
        p.x += stack*band*(.193*sin(5.*PI*fold+1.34*su)+.051*cos(19.*u));
        p.y += stack*band*.044*sin(5.*PI*fold+7.6*u);
    } else if (sail_type == 2) {
        // The free lower edge of a staysail can bow under pressure.
        p.x += .156*su*reach*cloth*side;
        p.y += .113*su*reach*cloth;
    }
    return p;
}

void vertex(){
    // Extra samples close to the boom resolve the gathered reef folds.
    vec2 uv = UV;
    if (sail_type == 0) uv.y *= mix(.37+.63*uv.y,1.,smoothstep(.48,.96,cloth));
    VERTEX = sail_point(uv);
    // Skip cloth tangent reconstruction for all shadow cascades.
    if (IN_SHADOW_PASS) {
        vec3 light_axis = vec3(MODELVIEW_MATRIX[0].z,MODELVIEW_MATRIX[1].z,MODELVIEW_MATRIX[2].z);
        // A two-sided sheet must cast onto the deck without occluding its
        // transmitted light. Bias the shadow sample away from the sun.
        VERTEX -= light_axis*.093;
    } else {
        vec2 q = vec2(uv.x,min(.977,uv.y));
        vec3 du = sail_point(q+vec2(.002,0.))-sail_point(q-vec2(.002,0.));
        vec3 dv = sail_point(q+vec2(0.,.002))-sail_point(q-vec2(0.,.002));
        if (length(du)<.000004) du = clew-tack;
        vec3 n = cross(du,dv);
        NORMAL = length(n) > 1e-7 ? normalize(n) : vec3(-1.,0.,0.);
        TANGENT = normalize(du);
        BINORMAL = normalize(cross(NORMAL,TANGENT));
    }
    float chord = mix(distance(tack,clew),distance(throat,peak),uv.y);
    fabric_m = vec2(chord*uv.x,distance(tack,throat)*uv.y);
    reef_bundle = sail_type == 0 ? (1.-smoothstep(.04,.96,cloth))*(1.-smoothstep(.12,.59,fabric_m.y)) : 0.;
    UV = uv;
}

// Box-filtered ink conserves the coverage of a stitch narrower than a pixel.
float stripe(float dist, float half_width, float pixel) {
    float w = max(.00001,pixel);
    return clamp((min(half_width,dist+w*.5)-max(-half_width,dist-w*.5))/w,0.,1.);
}
float patch(float r,float radius,float pixel) {
    float w = max(.0001,pixel*.63);
    return 1.-smoothstep(radius-w,radius+w,r);
}

// Low-frequency irregular sizing from the loom. No new texture or baked
// lighting: the fields live on the sail and do not depend on view or time.
float bolt_hash(vec2 cell){
    vec3 p=fract(vec3(cell.xyx)*vec3(.1031,.1030,.0973));
    p+=dot(p,p.yzx+33.33);
    return fract((p.x+p.y)*p.z);
}
float sizing(vec2 p){
    vec2 k=floor(p),s=fract(p);
    s=s*s*(3.-2.*s);
    return mix(mix(bolt_hash(k),bolt_hash(k+vec2(1.,0.)),s.x),
               mix(bolt_hash(k+vec2(0.,1.)),bolt_hash(k+vec2(1.)),s.x),s.y);
}
void fragment(){
    vec2 uv = UV;
    float width = mix(distance(tack,clew),distance(throat,peak),uv.y);
    float height = distance(tack,throat);
    float panel = uv.x * panels;
    float seam_x = (fract(panel+.5)-.5)*width/panels;
    vec2 edge = min(uv,1.-uv)*vec2(width,height);
    vec2 aa = max(fwidth(uv)*vec2(width,height),vec2(.0001));
    float px = max(aa.x,aa.y);
    float overlap = stripe(seam_x,.021,aa.x);
    // Individual waxed stitches at deck distance. Above the Nyquist limit
    // use the mean thread coverage instead of a sparkling dashed line.
    float stitch_phase = fabric_m.y/.013;
    float stitch_lod = 1.-smoothstep(.16,.48,fwidth(stitch_phase));
    float needle = .62+.36*stitch_lod*cos(TAU*stitch_phase);
    float stitching = stripe(abs(seam_x)-.018,.0026,aa.x)*needle;
    float visible_seam = 1.-smoothstep(.39,.94,fwidth(panel));
    overlap *= visible_seam;
    stitching *= visible_seam;
    float hem = min(edge.x,edge.y);
    float tape = patch(hem,.074,px);
    float piping = stripe(hem-.076,.0048,px)+stripe(hem-.018,.0061,px);
    float radius = length(edge);
    float corner = .46*patch(radius,.84,px)+.37*patch(radius,.58,px)+.25*patch(radius,.32,px);
    float fan = stripe(radius-.84,.007,px)+stripe(radius-.58,.006,px)+stripe(radius-.32,.005,px);
    float reef = 0.;
    float eye = 0.;
    float tail = 0.;
    float salt_line = 0.;
    if (sail_type == 0){
        // Reef cringles and nettles, measured from the head to keep their
        // spacing and size as rows disappear into the folded lower canvas.
        float row = (1.-uv.y)*cloth;
        float strip = (row-.548)*6.25;
        float active_row = smoothstep(-.35,-.2,strip)*(1.-smoothstep(2.19,2.33,strip));
        float ry = (floor(strip+.5)-strip)*height/(6.25*cloth);
        float rx = (fract(panel)-.5)*width/panels;
        reef = (stripe(ry,.032,aa.y)+stripe(abs(ry)-.042,.0034,aa.y))*active_row;
        float d = length(vec2(rx,ry));
        eye = (patch(d,.025,px)+.46*stripe(d-.034,.006,px))*active_row;
        float hang = .195+.036*sin(floor(panel)*11.39+seed);
        float sway = sin(4.1*sim_time+.74*panel+seed)*.064;
        tail = stripe(abs(rx+ry*(.17+sway))+.068*ry,.0061,aa.x)*active_row;
        tail *= patch(abs(ry+.5*hang),.5*hang,aa.y);
        salt_line = 1.-smoothstep(.0,.96,fabric_m.y);
    }
    // Each bolt is cut from different stock. Its weave is continuous in
    // metres, not stretched across the entire sail. Different UV offsets
    // at seams must not enter derivatives or produce spurious coarse mips.
    vec2 metric=fabric_m*1.61;
    vec2 dx=dFdx(metric),dy=dFdy(metric);
    float bolt=floor(panel);
    vec2 cut=fract(vec2(.367,.713)*(bolt+seed));
    vec2 fiber=metric+cut;
    float yarn=textureGrad(flax,fiber,dx,dy).g;
    float tooth=textureGrad(fuzz,fiber,dx,dy).r;
    vec2 slope=textureGrad(weave,fiber,dx,dy).xy*2.-1.;
    // Low-pass the source before using it for large dye/chafe marks. Using
    // the unfiltered scan here makes giant warp threads run up the sail.
    float fleck=textureLod(fuzz,fabric_m*.152+seed,5.).r;
    float canvas=textureLod(flax,uv*vec2(1.29,1.97)+seed,6.).g;
    float dressing=sizing(fabric_m*vec2(1.58,.71)+seed);
    float tone=1.+.61*(yarn-.404)+.50*(canvas-.404)+.12*(tooth-.716);
    tone+=.12*(dressing-.5);
    tone *= .98+.036*sin(bolt*37.12+seed)*visible_seam;
    float chafe = (1.-smoothstep(.0,.34,hem))+.49*salt_line+.91*reef_bundle;
    float stain = clamp(chafe*(.09+.12*dressing+.76*abs(fleck-.71)),0.,.51);
    float thick = clamp(.46*overlap+.34*stitching+.53*tape+.39*piping+.54*corner+.35*fan+.48*reef+.64*reef_bundle,0.,1.);
    vec3 base = vec3(.654,.551,.395)*tone;
    base *= 1.-vec3(.53,.77,.95)*stain;
    // The seam is more opaque in transmitted light, not a dark painted
    // stripe. In direct light the folded lap has an actual shallow ridge.
    base *= 1.-vec3(.29,.33,.37)*thick;
    base *= 1.-clamp(.81*eye+.69*tail,.0,.92);
    // Wet flax darkens and the weave lies flatter. Reinforcements keep
    // their relief even when saturated. The weather itself transitions
    // continuously in navigation.gd, so this needs no extra animation.
    float damp = clamp(storm*(.61+.30*tooth),0.,1.);
    ALBEDO = base*mix(vec3(1.),vec3(.76,.775,.795),damp);
    // Signed cross-slope of the two selvedges. Integrate each over the
    // pixel footprint and fade with the existing panel LOD. This creates
    // a highlight/shadow pair that follows the light, not fixed ink.
    float lap=(stripe(seam_x+.018,.005,aa.x)-stripe(seam_x-.018,.005,aa.x))*visible_seam;
    vec2 cloth_slope=slope*mix(.51,.35,damp)+vec2(.18*lap,0.);
    vec3 cloth_normal=normalize(vec3(cloth_slope,sqrt(max(.06,1.-dot(cloth_slope,cloth_slope)))));
    NORMAL_MAP=cloth_normal*.5+.5;
    NORMAL_MAP_DEPTH=1.;
    ROUGHNESS = mix(.67+.23*tooth,.49+.21*tooth,damp);
    SPECULAR = .163;
    // Transmission is a linear RGB transmittance (not extra emission).
    // Treat doubled seams, stacked corner patches and reefed folds as
    // extra optical depth; nettles and metal cringles are nearly opaque.
    float plies = 1.+1.15*thick+.55*reef_bundle+.30*damp;
    transmission = pow(vec3(.60,.49,.35),vec3(plies))
                   *(1.-.75*clamp(eye+tail,0.,1.));
}

void light(){
    float incidence = dot(NORMAL,LIGHT);
    float front = max(incidence,0.);
    float back = max(-incidence,0.);
    float grazing = 1.-min(1.,abs(incidence));
    // A slant path crosses more fibres than light normal to the sheet.
    // Retain a small wrapped lobe when the cloth is almost edge-on.
    vec3 path_t = mix(transmission,transmission*transmission,grazing*grazing);
    float forward_scatter = pow(max(0.,dot(-VIEW,LIGHT)),4.);
    float wrap = .07*grazing*grazing;
    // Rough linen scatters a little transmitted sunlight around narrow
    // running-rig shadows; leave direct face lighting fully shadowed.
    float transmit_shadow = LIGHT_IS_DIRECTIONAL ? mix(ATTENUATION,1.,.52) : ATTENUATION;
    vec3 scatter = path_t*back*(.74+.36*forward_scatter);
    DIFFUSE_LIGHT += LIGHT_COLOR*((front+wrap)*ATTENUATION+scatter*transmit_shadow)/PI;
}
