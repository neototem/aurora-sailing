shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform int surface_type = 0;
uniform int rigging_kind = 0;
instance uniform float drop = 0.;
uniform float wet_weather = 0.0;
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
    vec3 texel=texture(grain,uv).rgb;
    float r=texture(wear,uv).r;
    vec2 norm=texture(bump,uv).xy*2.0-1.0;
    float patina=texture(wear,vec2(local.z*.31,local.x*.17+local.y*.44)).r;
    // A persistent hull stain belongs to the boat, not to a flat world-space
    // water plane. Keep only a fraction of the immediate moving splash film.
    float pool = smoothstep(.28,.77,.56*patina+.44*r);
    float tide=1.-smoothstep(.08,1.14,world.y+(pool-.5)*.31);
    float rain=clamp(wet_weather,0.,1.);
    float wet=max(.72*tide,rain*mix(.46,.94,pool));
    float rough=.52;
    float metallic=0.0;
    float polish=0.;
    float depth=.0;
    vec3 glow=vec3(0.);
    if(surface_type==9){
        // Quarter-sawn teak with a dark edge where each deck plank meets pitch.
        vec3 timber=texel*vec3(.965,1.01,1.235);
        c=mix(c,timber,.68);
        rough=.42+r*.31;
        depth=.77;
        // Water fills the softer open pores before covering the whole deck.
        c*=1.-wet*mix(.15,.32,pool);
        polish=.09+.43*wet;
        rough=mix(rough,.30+.12*r,wet*.71);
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
        // Directional tool marks follow the remodeled brass surfaces.
        // The oxide is a rough low-metalness layer, not uniformly gold tint.
        float brass=smoothstep(.389,.711,COLOR.g);
        float brushing=texture(wear,vec2(local.x+local.z,local.y*8.3)).r;
        float oxide=smoothstep(.51,.81,.48*brushing+.40*r+.12*patina);
        vec3 alloy=mix(vec3(.505,.253,.072),vec3(.761,.486,.166),brass);
        c=mix(alloy,vec3(.135,.118,.068),oxide*.78)*(.903+.182*patina);
        metallic=mix(.92,.26,oxide);
        rough=mix(.181+.168*patina+.121*brushing,.57,oxide);
        depth=.14+.19*oxide;
        polish=.09+.15*wet;
    }else if(surface_type==2){
        c=vec3(.014,.037,.052);
        metallic=.61;
        polish=.86;
        rough=.079;
        glow=vec3(.081,.027,.004)*(.48+wet_weather);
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
        float hull_band=1.-smoothstep(.12,1.24,local.y+(pool-.5)*.52);
        wet=max(wet,.66*hull_band);
        // A discontinuous salt bloom just above the usual wet line; fade it
        // once washed by rain, rather than drawing a white outline.
        float salt=4.*hull_band*(1.-hull_band)*pool*(1.-wet)*(1.-rain);
        c*=1.-.22*wet;
        c=mix(c,vec3(.39,.385,.342),.064*salt);
        rough=.292+.193*r-.047*wet+.13*salt;
        depth=.296;
        polish=.30+.60*wet;
    }else if(surface_type==6){
        c*=.71+patina;
        metallic=.39;
        rough=.481-.194*wet;
        depth=.39;
    }else if(surface_type==7){
        glow=vec3(4.4,1.957,.35)*(1.+wet_weather);
        rough=.15;
        polish=.87;
    }else{
        c*=1.-r*.158;
        rough=.385;
        polish=.34;
        depth=.156;
    }
    vec3 finish_normal=timber_normal(n,VERTEX,uv,depth*(1.-.23*wet)*norm);
    // Grow the reflection lobe when the projected microfacets become
    // subpixel. This curbs flashing highlights along wet rails and brass.
    vec3 nx=dFdx(finish_normal), ny=dFdy(finish_normal);
    float variance=min(.026,.18*(dot(nx,nx)+dot(ny,ny)));
    float base_rough=clamp(rough*(1.-.258*wet),.061,.94);
    float coat_rough=.246-.098*wet;
    NORMAL=finish_normal;
    ALBEDO=c;
    METALLIC=metallic;
    EMISSION=glow;
    ROUGHNESS=sqrt(sqrt(pow(base_rough,4.)+variance));
    CLEARCOAT=polish;
    CLEARCOAT_ROUGHNESS=sqrt(sqrt(pow(coat_rough,4.)+.65*variance));
}
