shader_type canvas_item;
render_mode unshaded;
// The same phase coefficients as climate.pressure_at. Pass pre-reduced
// world phases: a long passage must retain single metre accuracy on GPU.
uniform vec3 centre_phase;
uniform vec2 extent_m;
uniform vec2 grid_pitch;
uniform vec2 grid_offset;
uniform float automatic=1.;
uniform float fixed_pressure=1013.;
uniform float contours=2.;
uniform float atmospheric_ink=1.;
float line(float value,float thickness) {
 float d=abs(fract(value+.5)-.5);
 float pixel=max(.000001,fwidth(value));
 return 1.-smoothstep(.1*pixel,thickness*pixel,d);
}
float printing(vec2 p){
 vec3 a=fract(p.xyx*vec3(.1031,.11369,.13787));
 a+=dot(a,a.yzx+19.19);
 return fract((a.x+a.y)*a.z);
}
void fragment(){
 vec2 r=(UV-.5)*extent_m;
 vec3 q=centre_phase+6.283185307*vec3(dot(r,vec2(.000057,.000109)),
  dot(r,vec2(-.000108,.000036)),dot(r,vec2(.000038,-.000057)));
 float pressure=1012.6+6.95*cos(q.x+.52*sin(q.y)+.83)+4.3*sin(q.y-.97)+2.23*cos(q.z+.28);
 pressure=mix(fixed_pressure,pressure,automatic);
 float high=smoothstep(1001.,1023.,pressure);
 float low=1.-smoothstep(999.,1010.,pressure);
 vec3 dark=vec3(.032,.121,.169);
 vec3 ink=mix(dark,vec3(.064,.239,.273),high);
 ink=mix(ink,vec3(.16,.158,.193),low*.56);
 vec3 baro=mix(vec3(.95,.59,.38),vec3(.38,.79,.78),smoothstep(1001.,1013.,pressure));
 float bars=line(pressure/contours,1.18);
 float notable=line(pressure/(contours*3.),1.57);
 ink=mix(ink,baro,(.176*bars+.153*notable)*automatic*atmospheric_ink);
 vec2 chart_grid=UV*grid_pitch+grid_offset;
 float coarse=max(line(chart_grid.x,1.01),line(chart_grid.y,1.01));
 float fine=max(line(chart_grid.x*4.,.95),line(chart_grid.y*4.,.95));
 ink+=vec3(.44,.67,.72)*(.043*fine+.099*coarse);
 ink*=1.-.18*dot(UV-.5,UV-.5);
 ink+=(printing(floor(FRAGCOORD.xy))-.5)*.019;
 COLOR=vec4(ink,1.);
}
