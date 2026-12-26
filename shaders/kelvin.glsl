#[compute]
#version 450
// A local 128 m square wave tank that follows the ship in integer texels.
// R = surface displacement(m), G = vertical speed(m/s), B = white foam,
// A = the longer-lived population of submerged bubbles.
layout(local_size_x=8,local_size_y=8,local_size_z=1) in;
layout(set=0,binding=0) uniform sampler2D old_field;
layout(set=0,binding=1,rgba16f) uniform restrict writeonly image2D new_field;
layout(push_constant,std430) uniform Boat {
    vec2 shift;
    vec2 subpixel;
    vec2 heading;
    float speed;
    float dt;
    float clock;
    float impact;
    float yaw;
    float reset;
    vec4 impulse[4];
} boat;
const float CELL=.25;
const float RES=512.;
float sq(float x){return x*x;}
vec2 wave_at(vec2 st) {return textureLod(old_field,st,0.).rg;}
void main() {
    ivec2 id=ivec2(gl_GlobalInvocationID.xy);
    vec2 g=vec2(id)+.5;
    vec2 world=(g-RES*.5)*CELL;
    vec2 rel=world-boat.subpixel;
    vec2 tc=(g+boat.shift)/RES;
    vec2 step_x=vec2(1./RES,0.);
    vec2 step_z=step_x.yx;
    vec4 state=textureLod(old_field,tc,0.);
    vec2 lap=wave_at(tc+step_x)+wave_at(tc-step_x)+wave_at(tc+step_z)+wave_at(tc-step_z)-4.*state.rg;
    vec2 right=vec2(-boat.heading.y,boat.heading.x);
    float lateral=dot(rel,right);
    float side=sign(lateral);
    float aft=10.98-dot(rel,boat.heading);
    float s=clamp(boat.speed/5.2,0.,1.58);
    float dt=boat.dt;
    float abs_x=abs(lateral);
    float t=clamp(aft/21.34,0.,1.);
    float halfbeam=.122+2.966*pow(max(.0,sin(2.715*pow(t,1.068))),.809);
    float d=abs_x-halfbeam;
    float span=smoothstep(-.47,1.8,aft)*(1.-smoothstep(18.,22.72,aft));
    float front=exp(-sq((aft-4.05)*.219));
    float shoulder=exp(-sq((aft-14.25)*.196));
    float flank=exp(-sq((d-.16)*1.23));
    float stern=exp(-sq((aft-20.6)*.69)-sq(abs_x*.462));
    // Movement creates a high-pressure entrance and a low-pressure run.
    // The lateral pair of sources has a compensating negative return flow.
    float pressure=(1.-2.0*sq((d-.16)*1.23))*flank;
    // A second, mirrored entrance offsets the truncation near the stem.
    float mirror=(abs_x+halfbeam+.16)*1.23;
    pressure+=(1.-2.*sq(mirror))*exp(-sq(mirror));
    float forcing=span*pressure*(front*6.62-shoulder*1.94+.48)
        -stern*1.72 + exp(-sq((aft-22.)*.74)-sq(abs_x*.353))*.944;
    forcing*=.544*(s*(.37+.63*s)+.39*boat.impact);
    float edge=1.-smoothstep(53.,63.72,max(abs(world.x),abs(world.y)));
    // Semi-implicit integration of the damped 2D wave equation. At 45 Hz,
    // c*dt/dx stays below .30 even on the fastest reach.
    float c=clamp(.335*boat.speed,1.52,3.3);
    float drag=.469+.334*span*flank+6.0*(1.-edge);
    float vel=(state.g+dt*(sq(c/CELL)*lap.r+forcing-1.43*state.r+.957*lap.g))/(1.+drag*dt);
    float h=state.r+vel*dt;
    // Local surge transports aerated water clear of each shoulder.
    // Three incommensurate vortex lengths keep the foam moving after a tack.
    float phase=boat.clock;
    vec2 eddy=vec2(cos(rel.y*1.38+phase*.56)+.44*cos(rel.y*3.37-phase*2.22),
                   sin(rel.x*1.64+phase*.782)-.39*sin(rel.x*3.44-phase*1.7));
    float drift=span*exp(-.721*d*d)*(.524+.57*front)+.197*stern;
    vec2 flow=right*(side*s*drift*1.36+boat.yaw*stern*4.16)-boat.heading*stern*.51*s;
    flow+=eddy*(.168+.345*stern+.12*state.b);
    flow+=vec2(-.042,-.129);
    vec2 adv=textureLod(old_field,tc-flow*(dt/(CELL*RES)),0.).ba;
    float source=(.78+boat.impact*.671)*front+.355*(1.-front);
    float wake=span*exp(-sq((d-.27)*1.386))*source;
    float shear=clamp(1.21+.213*side*boat.yaw*4.3,.66,1.512);
    float injection=4.17*wake*shear+1.421*stern+.298*smoothstep(.54,.95,abs(vel));
    injection*=min(1.4,s)*(.883+.172*eddy.x*eddy.y);
    float white=adv.x*exp(-dt*(.395+.105*eddy.x));
    float air=adv.y*exp(-dt*.155);
    white+=(1.-white)*(1.-exp(-injection*dt));
    air+=(1.-air)*(1.-exp(-dt*(injection*.641+white*.279)));
    if(boat.reset>.5) {
        // The game starts under sail, so initialize with a developed wake.
        float age=max(0.,aft-20.)/max(.7,boat.speed);
        float trail=smoothstep(16.,22.,aft)*exp(-sq(lateral/(1.92+age*.38)));
        h=.113*forcing;
        vel=0.;
        white=s*(wake*.96+trail*exp(-age*.297));
        air=s*(wake+trail*exp(-age*.152));
    }
    // Gaussian pressure dip with a compensating rim. Its area integral
    // is zero, so each animal crossing redistributes water without
    // creating a persistent rise. The void fraction outlasts the film.
    if (boat.impulse[0].z>0.0) {
        for(int i=0;i<4;i++) {
            vec4 event=boat.impulse[i];
            if(event.z<=0.) break;
            vec2 r=(world-event.xy)/event.z;
            float u=dot(r,r);
            if (u>10.) continue;
            float signal=(u-1.)*exp(-u)*event.w;
            vel+=signal;
            h+=dt*signal;
            float gas=min(1.,abs(event.w)*1.84)*exp(-u*.375);
            white+=(1.-white)*gas;
            air+=(1.-air)*gas;
        }
    }
    float border=1.-smoothstep(59.,63.69,max(abs(world.x),abs(world.y)));
    imageStore(new_field,id,vec4(clamp(h,-.57,.74),clamp(vel,-2.36,2.36),
        clamp(white,0.,1.),clamp(air,0.,1.))*border);
}
