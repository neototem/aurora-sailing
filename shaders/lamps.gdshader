shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 glass : source_color;
uniform vec4 flame : source_color;
uniform float fuel = 0.;
uniform float humidity = 0.;
uniform bool hood = false;

// Prismatic rings are actual turned geometry. The optical axis stays near
// the middle belt, with darker glass between the Fresnel steps.
void fragment() {
    vec3 n = faceforward(NORMAL,-VIEW,NORMAL);
    float edge = clamp(1.-abs(dot(VIEW,n)),0.,1.);
    float y = 2.*UV.y-1.;
    float prism = fract(9.*UV.y);
    float border = min(prism,1.-prism);
    float visible = 1.-smoothstep(.021,.118,fwidth(UV.y));
    float groove = hood ? 0. : visible*(1.-smoothstep(.0,.13,border));
    float wick = exp(-4.1*y*y);
    float axis = (.65+.44*wick)*(.96-.21*edge);
    float swell = .937+.063*sin(12.56637*UV.x+.56);
    float transmitted = hood ? .92 : axis*swell;
    ALBEDO = glass.rgb*(.69+.33*wick)*(1.-.67*groove);
    NORMAL = n;
    METALLIC = .134;
    SPECULAR = .514;
    ROUGHNESS = .169+.034*groove-.032*humidity;
    CLEARCOAT = .463;
    CLEARCOAT_ROUGHNESS = .091;
    EMISSION = flame.rgb*fuel*transmitted*(1.-.49*groove);
}
