shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform int surface_type = 0;
uniform int rigging_kind = 0;
instance uniform float drop = 0.;
uniform float wet_weather = 0.0;
uniform float lanterns=0.0;
uniform sampler2D wash : filter_linear, repeat_disable;
uniform bool has_wash = false;
uniform float sea_time = 0.;
uniform float sun_bounce = 0.;
uniform sampler2D grain : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D bump : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D wear : filter_linear_mipmap_anisotropic,repeat_enable;
varying vec3 local;
varying vec3 world;

void vertex(){
    if (drop > 0.) {
        vec3 down = (inverse(MODEL_MATRIX)*vec4(0.,-1.,0.,0.)).xyz;
        VERTEX += down*(4.*UV.y*(1.-UV.y)*drop);
    }
    if (rigging_kind > 0) {
        float span = length(MODEL_MATRIX[1].xyz);
        if(rigging_kind == 1 || rigging_kind == 5) {
            COLOR.rgb = rigging_kind == 1 ? vec3(.525,.371,.221) : vec3(.683,.497,.272);
            UV.y *= span*.401;
        } else if(rigging_kind == 2) {
            COLOR.rgb = vec3(.126,.106,.084);
        } else if(rigging_kind == 3) {
            COLOR.rgb = vec3(.704,.449,.267);
            UV *= vec2(.346,span*.463);
        } else {
            COLOR.rgb = vec3(.395,.201,.115);
        }
    }
    local = VERTEX;
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Build the tangent frame from the actual board/cylinder projection. Hull
// planks, swept deck and turned spars each have their own grain direction.
vec3 timber_normal(vec3 n, vec3 pos, vec2 uv, vec2 slope) {
    vec3 px=dFdx(pos);
    vec3 py=dFdy(pos);
    vec2 tx=dFdx(uv);
    vec2 ty=dFdy(uv);
    vec3 a=cross(py,n);
    vec3 b=cross(n,px);
    vec3 t=a*tx.x + b*ty.x;
    vec3 u=a*tx.y + b*ty.y;
    float inv=inversesqrt(max(0.00000000001,max(dot(t,t),dot(u,u))));
    return normalize(n + (t*slope.x + u*slope.y)*inv);
}

float fleck(vec2 p){
    vec3 v=fract(p.xyx*vec3(.1031,.103,.0973));
    v+=dot(v,v.yzx+33.33);
    return fract((v.x+v.y)*v.z);
}

// Pools collect in shallow depressions, independently of the veneer UV seams.
float low_spot(vec2 p){
    vec2 cell=floor(p);
    vec2 f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(fleck(cell),fleck(cell+vec2(1.,0.)),f.x),
               mix(fleck(cell+vec2(0.,1.)),fleck(cell+vec2(1.)),f.x),f.y);
}

// Signed radial slope around a short-lived, randomly placed raindrop.
// Suppress rings narrower than a pixel, especially at grazing angles.
vec2 impact_slope(vec2 st,float time){
    vec2 p=st*4.76;
    vec2 cell=floor(p);
    float tick=time*1.91+fleck(cell);
    vec2 key=cell+vec2(17.,71.)*mod(floor(tick),1024.);
    vec2 q=fract(p)-.5+.382*(vec2(fleck(key),fleck(key.yx+13.7))-.5);
    float radius=length(q);
    float age=fract(tick);
    float band=radius-.312*age-.031;
    float slope=sin(band*56.)*exp(-band*band*219.);
    float footprint=max(length(dFdx(p)),length(dFdy(p)));
    float resolved=1.-smoothstep(.071,.26,footprint);
    float strength=smoothstep(.0,.12,age)*(1.-smoothstep(.19,.77,age));
    return q/max(.01,radius)*slope*strength*resolved;
}

// Crossed ripple trains concentrate reflected light into thin moving bands.
// The projection compresses vertically on the curved side of the hull.
float caustic(vec2 p, float t){
    vec2 w=vec2(p.x*2.34+p.y*.53-t*.97,p.y*5.18-p.x*.46+t*1.17);
    w+=1.39*sin(p*vec2(.77,1.68)+vec2(.51,-.32)*t);
    w+=.86*sin(w.yx*.91+vec2(-.66,.83)*t)+.58*sin(p*vec2(4.43,7.11)+t*.77);
    float a=sin(w.x)+.65*sin(w.y*1.26+w.x*.56);
    float b=sin(w.y*.81-w.x*.37)+.53*sin(w.x*1.23+w.y*.235);
    float light=exp(-13.*a*a)+.67*exp(-17.*b*b);
    return light*(.33+.82*low_spot(p*vec2(.92,1.7)-t*.169))*(1.-smoothstep(.49,2.4,length(fwidth(w))));
}

float retention(vec2 wood, float pore, float board, float seam){
    float broad=low_spot(wood*vec2(1.62,.84)+vec2(.67,.35));
    float fine=low_spot(wood*vec2(6.15,3.71));
    float low=.61*broad+.23*fine+.16*board+.54*pore+.09*seam;
    return smoothstep(.403,.631,low);
}

void fragment(){
    vec3 n=faceforward(NORMAL,-VIEW,NORMAL);
    vec2 uv=UV;
    if (surface_type==0 || surface_type==9 || surface_type==4){
        uv=vec2(UV.y,UV.x);
    }
    vec3 c=pow(clamp(COLOR.rgb,vec3(.003),vec3(1.0)),vec3(2.09));
    // The grain runs across the transom. Its baked Z coordinate is
    // constant across the face so it cannot serve as a texture axis.
    if(surface_type==5 && local.z>9.7){
        vec2 end_grain = vec2(local.x*.22,local.y*.735);
        float across = abs(normalize(cross(dFdx(local),dFdy(local))).z);
        uv = mix(uv,end_grain,smoothstep(.81,.94,across));
    }
    float plank=0.;
    if(surface_type==9){
        plank=fleck(vec2(floor(local.x/.172),8.47));
        uv+=vec2(plank,.33*plank);
    }
    vec3 texel=texture(grain,uv).rgb;
    float r=texture(wear,uv).r;
    vec2 norm=texture(bump,uv).xy*2.0-1.0;
    float patina=texture(wear,vec2(local.z*.31,local.x*.17+local.y*.44)).r;
    float above=world.y;
    float tide=1.0-smoothstep(.12,1.25,above+(patina-.46)*.21);
    float sheen=0.;
    if(has_wash){
        vec2 sample_uv=vec2((clamp((local.z+11.32)/21.50,0.,1.)*47.+.5)/48.,
                            mix(.25,.75,smoothstep(-.34,.34,local.x)));
        vec2 heights=textureLod(wash,sample_uv,0.).rg;
        above=world.y-heights.x;
        // Wet strakes keep a ragged line of salt water long after a crest
        // falls away. The highest wet point follows the boat as it rolls.
        float run=low_spot(vec2(local.z*9.+local.x*.81,local.y*1.35))-.5;
        float residue=world.y-heights.y+.155*run+.27*(patina-.58);
        float fresh=1.-smoothstep(-.065,.139,above);
        float damp=1.-smoothstep(-.095,.158,residue);
        tide=max(fresh,.74*damp);
        sheen=max(fresh,damp*.55);
    }
    float wet=max(tide,.73*wet_weather);
    float rough=.52;
    float metallic=0.0;
    float polish=0.;
    float depth=.0;
    vec3 glow=vec3(0.);
    if(surface_type==9){
        // The exposed crowns bleach while the pitch and end grain hold water.
        vec2 wood=local.xz;
        float joint=abs(fract(wood.x/.172+.5)-.5)*.172;
        float footprint=fwidth(wood.x);
        float seam=(1.-smoothstep(.002,.009+footprint,joint))*(1.-smoothstep(.014,.069,footprint));
        float grain_wear=texture(wear,uv*vec2(.41,1.71)).r-.647;
        float water=max(tide,retention(wood,grain_wear,plank,seam)*wet_weather);
        wet=max(tide,wet_weather*(.37+.63*water));
        vec3 timber=texel*vec3(.965,1.01,1.235);
        c=mix(c,timber,.67)*(.88+.215*plank+grain_wear*.53);
        float bleaching=(1.-low_spot(wood*vec2(1.62,.84)+vec2(.67,.35)))*(1.-.82*wet);
        c=mix(c,vec3(.379,.325,.273),bleaching*.31);
        c*=1.-.27*seam-.207*wet-.181*water;
        rough=mix(.37+.36*r,.139+.108*r,water);
        depth=.92-.52*water;
        polish=.111+.17*wet+.611*water;
        if(wet_weather>.04){
            vec2 rain=impact_slope(wood,sea_time);
            n=timber_normal(n,VERTEX,wood,rain*(.044+.215*water)*wet_weather);
        }
    }else if(surface_type==0){
        // Oiled mahogany, brighter at exposed arrises.
        vec3 varnish=texel*vec3(18.4,31.4,44.);
        c*=clamp(.42+.94*varnish,vec3(.57),vec3(1.55));
        rough=.24+.31*r;
        polish=.49+.28*wet;
        depth=2.3;
        if(rigging_kind==3) {
            // Bronze bands and dark seizings around the gaff.
            float y=local.y+.5;
            float steel=min(min(abs(y-.035),abs(y-.565)),min(abs(y-.88),abs(y-.972)));
            float band=1.-smoothstep(.007,.011,steel);
            c=mix(c,vec3(.51,.277,.067),band);
            metallic=.82*band;
            if(abs(y-.145)<.015 || abs(y-.838)<.007) c*=.16;
        } else if(rigging_kind==4) {
            float strap=1.-smoothstep(.106,.126,abs(local.x));
            float pin=1.-smoothstep(.074,.103,length(local.xy));
            c=mix(c,vec3(.041,.028,.013),strap);
            c=mix(c,vec3(.586,.274,.056),pin);
            metallic=.41*strap+.5*pin;
        }
    }else if(surface_type==1){
        // Brass flashes at grazing angles, darker where handling has worn it.
        float brass = smoothstep(.389,.711,COLOR.g);
        float brushing=texture(wear,vec2(local.x+local.z,local.y*8.3)).r;
        float oxidation=smoothstep(.508,.769,.48*brushing+.52*r);
        metallic=.887-.148*oxidation;
        c=mix(vec3(.505,.253,.072),vec3(.761,.486,.166),brass);
        c=mix(c,vec3(.182,.143,.068),oxidation*.58);
        c*=.903+.182*patina;
        rough=.181+.168*patina+.121*brushing+.082*oxidation;
        depth=.334;
        polish=.142;
    }else if(surface_type==2){
        c=vec3(.014,.037,.052);
        metallic=.61;
        polish=.86;
        rough=.079;
        float room=.75+.25*sin(floor(local.z*1.451)*1.419+local.x*.7);
        glow=vec3(.066,.024,.004)*(.41+wet_weather)+lanterns*vec3(1.65,.604,.109)*room;
        if(lanterns>.5){
            float slat=abs(fract(12.71*local.y)-.5);
            glow*=mix(.57,1.,smoothstep(.05,.16,slat));
        }
    }else if(surface_type==3){
        float turn=(UV.x*3.+UV.y*14.7)*6.283185;
        float fade=1.-smoothstep(.32,2.9,fwidth(turn));
        float laid=(.28*sin(turn)+.089*sin(3.*turn+.31))*fade;
        c*=1.024+laid+.285*(r-.54);
        rough=.822;
        norm=vec2(laid*1.17,laid*.38);
        depth=.72;
    }else if(surface_type==4){
        metallic=.32;
        c=mix(c,vec3(.021,.017,.013),.118+.44*r);
        rough=.49+.28*r;
        depth=.16;
    }else if(surface_type==5){
        // Marine enamel: let the strakes and the residual wood grain show through.
        float paint=clamp(dot(texel,vec3(.51,2.98,.663)),.16,1.7);
        c=mix(c,vec3(.012,.041,.065),.28)*(.718+.554*paint);
        c*=1.-.166*wet-.061*sheen;
        rough=.292+.193*r-.055*wet-.045*sheen;
        depth=.296;
        polish=.32+.36*wet+.22*sheen;
    }else if(surface_type==6){
        c*=(.53+.584*patina)*(1.-.14*wet);
        metallic=.22;
        rough=.51-.197*wet;
        polish=.23+.42*sheen;
        depth=.39;
    }else if(surface_type==7){
        glow=vec3(4.4,1.957,.35)*(.724+wet_weather+2.4*lanterns);
        rough=.15;
        polish=.87;
    }else{
        c*=1.-r*.158-.092*wet;
        rough=.385-.053*sheen;
        polish=.34+.31*sheen;
        depth=.156;
        // The painted coachroof and the boot stripe share enamel. The
        // coachroof has fifteen boards on each of the three deckhouses.
        float roof=smoothstep(.39,1.58,local.y);
        vec2 wood=local.xz;
        float pitch=(wood.y>1.35?2.83:(wood.y> -5.1?2.618:1.46))/15.;
        float board=floor(wood.x/pitch+.5);
        float channel=smoothstep(.39,.478,abs(wood.x/pitch-board))
                     *(1.-smoothstep(.012,.058,fwidth(wood.x)));
        float panel=fleck(vec2(board,73.*pitch));
        float soak=retention(wood,r-.651,panel,channel)*wet_weather;
        float undercoat=.765+.119*panel+.46*(r-.65)+.281*(texel.g-.19);
        c*=mix(1.,undercoat*(1.-.18*channel-.15*soak),roof);
        polish=mix(polish,.203+.52*soak,roof);
        rough=mix(rough,.485-.248*soak,roof);
        depth+=.51*roof;
        if(wet_weather>.04){
            vec2 rain=impact_slope(wood+.31,sea_time);
            n=timber_normal(n,VERTEX,wood,rain*(.066+.148*soak)*wet_weather*roof);
        }
    }
    if(has_wash && surface_type!=9){
        vec3 outward=mat3(INV_VIEW_MATRIX)*n;
        float reach=(1.-smoothstep(.06,1.78,above))*smoothstep(-1.5,-.04,above);
        float facing=.33+.67*smoothstep(-.14,.68,-outward.y);
        vec2 side=vec2(local.z+.46*local.x,world.y+local.x*.32);
        float refracted=caustic(side,sea_time);
        vec3 tint=mix(vec3(.081,.101,.085),vec3(.044,.117,.138),sun_bounce);
        glow+=tint*(sqrt(max(c,vec3(0.)))+.071)*facing*reach*sun_bounce*(.19+.94*refracted);
    }
    NORMAL=timber_normal(n,VERTEX,uv,depth*norm);
    ALBEDO=c;
    METALLIC=metallic;
    EMISSION=glow;
    ROUGHNESS=clamp(rough*(1.0-.258*wet),.061,.94);
    CLEARCOAT=polish;
    CLEARCOAT_ROUGHNESS=.235-.089*wet;
}
