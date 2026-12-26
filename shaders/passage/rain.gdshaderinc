// Short capillary-gravity waves from the largest drops. The unresolved
// fraction of slope variance is transferred to the specular distribution.
// The lattice drifts with the skin of the ocean, not with the ship or eye.
uniform float precipitation_rate = 0.;
vec3 rain_seed(vec2 cell) {
 // Wrap the integer cell, not the wave radius. The domains repeat over
 // the same 10 km as detail_origin. Keep the hash arithmetic integer to
 // avoid losing the low bits after a long passage.
 uvec2 id = uvec2(mod(cell,vec2(40000.)));
 uint n = id.x*73856093u ^ id.y*19349663u;
 uvec3 m = uvec3(n) ^ uvec3(78351u,211091u,431897u);
 m ^= m >> uvec3(16u);
 m *= 2246822519u;
 m ^= m >> uvec3(13u);
 m *= 3266489917u;
 m ^= m >> uvec3(16u);
 return vec3(m & uvec3(65535u))*(1./65536.);
}
vec2 rain_front(vec2 address, float seconds, float rain) {
 vec2 cell=floor(address);
 vec3 seed=rain_seed(cell);
 // Centres remain far enough inside the cell that the dying ripple
 // cannot be clipped by a neighbour. Offset layers fill the gaps.
 vec2 delta=(fract(address)-(.5+.39*(seed.xy-.5)))*.25;
 float r=length(delta);
 float period=.304+seed.x*.373;
 float tick=seconds/period+seed.z;
 float t=fract(tick)*period;
 float size=fract(seed.z*11.96+floor(tick)*.61803399);
 float alive=smoothstep(.0,.015,t)*(1.-smoothstep(.112,.271,t));
 alive*=1.-smoothstep(.053,.075,r);
 alive*=smoothstep(-.104,.18,rain-size);
 // About 24 cm/s at the capillary minimum. The leading ring contains
 // a narrow trough and a smaller oscillation following it.
 float x=(r-.238*t-.004)*89.;
 float wave=sin(2.17*x)*exp(-.394*x*x);
 return delta/max(.001,r)*(.186+.132*seed.y)*alive*wave;
}
vec2 rain_slopes(vec2 world, float seconds, float footprint) {
 if(precipitation_rate<.016 || footprint>=.026) return vec2(.0);
 vec2 p=world*4.;
 vec2 a=rain_front(p,seconds,precipitation_rate);
 vec2 b=rain_front(p.yx+vec2(.471,.533),seconds+.153,precipitation_rate);
 return (a+b.yx)*(1.-smoothstep(.004,.026,footprint));
}
