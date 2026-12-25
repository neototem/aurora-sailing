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
varying float fold_valley;
varying float sail_height;
varying float chord;
varying float sleeve;
varying vec3 transmission;

// Three displacements share the same constraints at the four corners:
// aerodynamic camber, travelling slack and fan folds at the load points.
// The fourth component stores cavity shading on the inside of a fold.
vec4 sail_point(vec2 uv) {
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

    // The draft peaks just forward of mid-chord. Its centre shifts aft
    // towards the head, where the leech twists away from the boom.
    float draft = su*(1.+(.39-.28*v)*cos(PI*u));
    float pressure = (1.051+.068*gust)*draft*sv;
    float edge = sv*u*u;
    float leech = sin(12.7*v-4.72*t+1.39*u)+.41*sin(25.*v-7.86*t);
    float ripple = sin(19.9*u-6.5*t+v*4.73)+.32*sin(31.3*u+2.37*v-9.4*t);
    float mid = sin(9.6*v-3.1*t-5.6*u)+.46*sin(16.*v-2.78*t-7.3*u);
    float twist = .336*edge*(.34+.66*v);
    float flying = (.046+.072*storm+.159*loose)*edge*leech;
    float flap = sv*su*(ripple*(.012+.102*loose+.027*storm)+.058*mid);

    // Tension radiates from the tack, clew and peak. These folds are
    // attached to the cloth, so a passing gust only flexes their depth.
    float tight = smoothstep(.0,.054,u)*smoothstep(.0,.061,v)*smoothstep(.0,.046,1.-v);
    float tack_ray = 26.*v/(.207+u+.67*v)+.41*mid;
    float clew_ray = 24.*v/(1.178-u+.61*v)+.28*gust;
    float peak_ray = 21.*(1.-v)/(1.234-u+.58*(1.-v));
    float low = 1.-smoothstep(.0,.51,v);
    float upper = smoothstep(.46,1.,v);
    float tack_fold = (sin(tack_ray)+.26*cos(1.71*tack_ray))*low*(1.-u);
    float clew_fold = sin(clew_ray+.86)*low*u;
    float peak_fold = sin(peak_ray+.36*gust)*upper*u;
    float broad = sin(17.*v+4.*u+2.7*su+.32*mid+seed);
    float folds = tight*(tack_fold+clew_fold+peak_fold+.33*su*broad);
    float scallop = cos(TAU*u*panels);
    float crease = (.079-.021*tension+.024*storm)*folds;
    p.x += reach*cloth*(belly*side*(pressure+twist-.011*scallop*sv)+flying+flap+crease);
    p.z -= cloth*reach*(.185*edge+(.098+.164*tension)*su*sv);
    p.y -= .102*cloth*su*sv*reach*(1.39-tension);
    float valley = .48*folds+.08*scallop*sv+.052*broad;

    if(sail_type == 0) {
        // Concentrate loose cloth on the boom. Each tied bay between
        // gaskets sags at the middle, overhanging the sides of the spar.
        float stack = 1.-smoothstep(.04,.96,cloth);
        float fold = min(1.,v*max(1.,cloth*13.));
        float bay = sin(PI*(p.z-tack.z)*.739);
        float weight = bay*bay;
        float band = sin(PI*fold)*smoothstep(.0,.12,su);
        float wave = sin(5.*PI*fold+1.14*su+.75*weight);
        p.x += stack*band*((.112+.109*weight)*wave+.032*cos(19.*u));
        p.y -= stack*band*(.084*weight+.036*sin(4.*PI*fold+7.6*u));
        valley += stack*band*(.42*wave-.18);
    } else if (sail_type == 2) {
        p.x += .187*su*reach*cloth*side;
        p.y += (.149-.069*loose)*su*reach*cloth;
    }
    return vec4(p,valley);
}

void vertex(){
    vec2 uv = UV;
    if (sail_type == 0) uv.y *= mix(.37+.63*uv.y,1.,smoothstep(.48,.96,cloth));
    vec4 sample_p = sail_point(uv);
    VERTEX = sample_p.xyz;
    if (IN_SHADOW_PASS) {
        vec3 light_axis = vec3(MODELVIEW_MATRIX[0].z,MODELVIEW_MATRIX[1].z,MODELVIEW_MATRIX[2].z);
        // Thin canvas rendered into soft sun cascades can sample its own
        // back face. Offset the caster along the light ray (not the sheet
        // normal), keeping its projected outline and the receiving rigging.
        // Estimate local incidence from the loaded draft; avoid two complete
        // flutter evaluations per vertex in every shadow cascade.
        float u=uv.x,v=uv.y;
        float reach=sail_type==0 ? 1. : 1.-v;
        float pressure=cloth*belly*side*reach*PI;
        vec3 along=mix(clew-tack,peak-throat,v);
        vec3 rise=mix(throat-tack,peak-clew,u);
        along.x+=pressure*cos(PI*u)*sin(PI*v);
        rise.x+=pressure*sin(PI*u)*cos(PI*v);
        vec3 patch_n=cross(along,rise);
        float mu=clamp(abs(dot(patch_n,light_axis))/max(length(patch_n),.0001),.075,1.);
        float penumbra=.072*sqrt(max(0.,1.-mu*mu))/mu;
        float depth_bias=clamp(.090+penumbra,.093,.69);
        VERTEX -= light_axis*depth_bias;
    } else {
        // Two forward samples resolve the tangent frame. At a triangular
        // head the chord vanishes, so fall back to the foot direction.
        vec3 du = sail_point(uv+vec2(.002,0.)).xyz-VERTEX;
        vec3 dv = sail_point(uv+vec2(0.,.002)).xyz-VERTEX;
        if (dot(du,du)<.000000000016) du = clew-tack;
        vec3 n = cross(du,dv);
        NORMAL = length(n) > 1e-7 ? normalize(n) : vec3(-1.,0.,0.);
        TANGENT = normalize(du);
        BINORMAL = normalize(cross(NORMAL,TANGENT));
    }
    chord = mix(distance(tack,clew),distance(throat,peak),uv.y);
    sail_height = distance(tack,throat);
    fabric_m = vec2(chord*uv.x,sail_height*uv.y);
    reef_bundle = sail_type == 0 ? (1.-smoothstep(.04,.96,cloth))*(1.-smoothstep(.12,.59,fabric_m.y)) : 0.;
    fold_valley = sample_p.w;
    sleeve = (VERTEX.z-tack.z)*.739;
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
    float width = chord;
    float height = sail_height;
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
    // Two separate laps stay area-correct when one pixel spans both
    // rows. Stagger the needle holes so the close rows are not twins.
    float wax = .62+.36*stitch_lod*cos(TAU*stitch_phase);
    float return_wax = .62+.36*stitch_lod*cos(TAU*(stitch_phase+.46));
    float stitching = stripe(seam_x+.018,.0026,aa.x)*wax
                    + stripe(seam_x-.018,.0026,aa.x)*return_wax;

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
    float gasket = 0.;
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
        float wrap = abs(fract(sleeve+.5)-.5);
        gasket = stripe(wrap-.012,.006,fwidth(sleeve))*reef_bundle;
        // Bronze lacing eyes along both spars align with the rope turns.
        float tie = length(vec2(seam_x,edge.y-.089));
        eye = max(eye,(.72*patch(tie,.019,px)+.55*stripe(tie-.026,.005,px)));

    }
    // Small puckers along doubled seams and under the clew reinforcement.
    float y = fabric_m.y;
    vec2 bends = vec2(16.*y+5.*uv.x+seed,29.*y+12.*uv.x);
    vec2 bend_pass = 1.-smoothstep(vec2(.24),vec2(.52),fwidth(bends)/TAU);
    float pull = dot(sin(bends)*bend_pass,vec2(1.,.38));
    float pucker = pull*(1.-smoothstep(.02,.184,abs(seam_x)))*visible_seam;
    float fine = sin(31.*edge.y/(.85+edge.x)+.4*pull);
    fine *= (1.-smoothstep(.1,1.9,radius))*(1.-smoothstep(.039,.11,px));
    // Bolt offsets change at seams, but never enter the mip gradients.
    vec2 metric=fabric_m*1.61+vec2(pucker*.007,fine*.005);
    vec2 dx=dFdx(metric),dy=dFdy(metric);
    // This flax scan has ~248 warp and ~184 weft repeats per tile.
    // Fade the unresolved carrier, not seams, coloured bolts or the mesh.
    // Use projected derivatives rather than camera range: a nearby
    // sail seen edge-on can already be well past Nyquist.
    vec2 thread_rate=vec2(length(vec2(dx.x,dy.x))*248.,
                          length(vec2(dx.y,dy.y))*184.);
    float rate=max(thread_rate.x,thread_rate.y);
    float unresolved=smoothstep(.34,.85,rate);
    // A gentle prefilter covers the strong second harmonics in the yarn;
    // keep the driver's anisotropic footprint in the grazing direction.
    float guard=mix(1.,1.24,unresolved);
    dx*=guard;
    dy*=guard;
    float bolt_id=floor(panel);
    vec2 cut=fract(vec2(.367,.713)*(bolt_id+seed));
    vec2 fiber=metric+cut;
    float yarn=textureGrad(flax,fiber,dx,dy).g;
    float tooth=textureGrad(fuzz,fiber,dx,dy).r;
    vec2 slope=textureGrad(weave,fiber,dx,dy).xy*2.-1.;
    // Small corrections retain resolved yarn and broad slubs. Mean values
    // are measured from the linear albedo and roughness of these maps.
    yarn=mix(yarn,.410,.19*unresolved);
    tooth=mix(tooth,.718,.19*unresolved);
    slope*=1.-.26*unresolved;
    float fleck=textureLod(fuzz,fabric_m*.152+seed,5.).r;
    float canvas=textureLod(flax,uv*vec2(1.29,1.97)+seed,6.).g;
    float dressing=sizing(fabric_m*vec2(1.58,.71)+seed);
    float bolt=sin(bolt_id*37.12+seed)*visible_seam;
    float wash=sin(5.26*uv.x-3.33*uv.y+seed+.38*fold_valley);
    float tone=1.+.61*(yarn-.404)+.50*(canvas-.404)+.12*(tooth-.716)+.12*(dressing-.5);
    tone*=.986+.044*bolt+.036*wash;
    tone*=1.+.149*fold_valley+.024*pucker+.034*fine;
    float chafe = (1.-smoothstep(.0,.34,hem))+.49*salt_line+.91*reef_bundle;
    float stain = clamp(chafe*(.09+.12*dressing+.76*abs(fleck-.71)),0.,.51);
    float thick = clamp(.46*overlap+.34*stitching+.53*tape+.39*piping+.54*corner+.35*fan+.48*reef+.64*reef_bundle,0.,1.);
    vec3 base = vec3(.654,.551,.395)*tone;
    base *= 1.-vec3(.53,.77,.95)*stain;
    base *= 1.-vec3(.29,.33,.37)*thick;
    base *= 1.-clamp(.81*eye+.69*tail,.0,.92);
    base = mix(base,vec3(.134,.076,.032),gasket);
    // Detail and optical depth remain stable even while sails are folded.
    float damp=clamp(storm*(.61+.30*tooth),0.,1.);
    ALBEDO=base*mix(vec3(1.),vec3(.76,.775,.795),damp);
    float lap=(stripe(seam_x+.018,.005,aa.x)-stripe(seam_x-.018,.005,aa.x))*visible_seam;
    vec2 cloth_slope=slope*mix(.51,.35,damp)+vec2(.18*lap+.034*pucker,.062*fine);
    vec3 cloth_normal=normalize(vec3(cloth_slope,sqrt(max(.06,1.-dot(cloth_slope,cloth_slope)))));
    NORMAL_MAP=cloth_normal*.5+.5;
    NORMAL_MAP_DEPTH=1.;
    ROUGHNESS=mix(.67+.23*tooth,.49+.21*tooth,damp);
    SPECULAR=.163;
    float density=clamp(1.031+.12*bolt+.187*fold_valley+.109*wash-.34*stain,.65,1.27);
    float plies=1.+1.15*thick+.55*reef_bundle+.30*damp;
    float glancing=1.-abs(dot(normalize(NORMAL),VIEW));
    transmission=pow(vec3(.60,.49,.35),vec3(plies))*density
               *(1.-.75*clamp(eye+tail,0.,1.))*(1.-.9*gasket)
               *(1.-glancing*vec3(.09,.13,.17));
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
