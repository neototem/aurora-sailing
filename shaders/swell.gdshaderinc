// Long trains from several distant wind systems pass through the local
// wind sea. Components pack (horizontal wave vector, phase, amplitude).
// The CPU carries each phase across origin shifts and evaluates the same
// sinusoid under all the buoyancy probes. No simulation time loop here.
uniform vec4 long_waves[6];

vec3 swell_at(vec2 p){
 vec3 result=vec3(0.);
 for(int i=0;i<6;i++){
  vec4 train=long_waves[i];
  float angle=dot(p,train.xy)+train.z;
  result+=train.w*vec3(sin(angle),train.xy*cos(angle));
 }
 return result; // elevation and analytic XZ slope
}
