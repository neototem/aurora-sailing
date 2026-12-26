shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// A shared unit tube is scaled by the actual start/end anchors in ship.gd.
// Curvature is evaluated on the GPU: no per-frame mesh rebuilds or physics
// joints. sag_ratio is perpendicular deflection / span for a horizontal line.
uniform int line_type = 0; // 0: hemp, 1: wire runner, 2: served lanyard
uniform float wet_weather : hint_range(0.0, 1.0) = 0.0;
instance uniform float sag_ratio : hint_range(0.0, 0.08) = 0.009;
// The four bights per mast use this same tube grid and physical lay material.
// Bending on the existing grid avoids dynamic meshes when the sheet pays out.
instance uniform float bend_radians : hint_range(0.0, 3.3) = 0.0;
varying float arc_m;
varying float length_m;
varying float radius_m;
varying vec3 axis_view;

// Parallel transport without roll from the undeformed +Y axis to the curve
// tangent. Keeping the tube cross-section perpendicular preserves its outline.
vec3 transport(vec3 v, vec3 tangent) {
    vec3 a = vec3(tangent.z, 0.0, -tangent.x);
    return v + cross(a, v) + cross(a, cross(a, v)) / (1.0 + tangent.y);
}
void vertex() {
    if (bend_radians > 0.0) {
        float theta=clamp(VERTEX.y+.5,0.,1.)*bend_radians;
        vec3 along=vec3(0.,cos(theta),sin(theta));
        vec3 inward=vec3(0.,-sin(theta),cos(theta));
        radius_m=.009; // 18 mm sheet in the 106 mm groove diameter
        arc_m=.062*theta;
        length_m=.062*bend_radians;
        VERTEX=vec3(radius_m*VERTEX.x,0.,0.)+inward*(radius_m*VERTEX.z-.062);
        NORMAL=normalize(vec3(NORMAL.x,0.,0.)+along*NORMAL.y+inward*NORMAL.z);
        axis_view=normalize(mat3(MODELVIEW_MATRIX)*along);
    } else {
        vec3 scale_m = max(vec3(length(MODEL_MATRIX[0].xyz),
                                length(MODEL_MATRIX[1].xyz),
                                length(MODEL_MATRIX[2].xyz)), vec3(0.00001));
        float chord = scale_m.y;
        float u = clamp(VERTEX.y + 0.5, 0.0, 1.0);
        // Gravity projected into the plane normal to the chord. A vertical,
        // tight halyard cannot bow sideways; heel rotates the boat under gravity.
        vec3 gravity_perp = vec3(-MODEL_MATRIX[0].y / scale_m.x, 0.0,
                                 -MODEL_MATRIX[2].y / scale_m.z);
        float dip = min(0.48, chord * clamp(sag_ratio, 0.0, 0.08));
        vec3 droop = dip * gravity_perp;
        float profile = 4.0 * u * (1.0 - u);
        // Small-sag catenary expansion; working line sag/chord is capped at .08.
        vec3 tangent = normalize(vec3(0., 1., 0.) + droop * (4.0 * (1.0 - 2.0*u) / chord));
        vec3 radial = vec3(VERTEX.x * scale_m.x, 0., VERTEX.z * scale_m.z);
        vec3 cross_section = transport(radial, tangent);
        VERTEX = vec3(0., u - 0.5, 0.) + (profile * droop + cross_section) / scale_m;
        // Undo the inverse scale that Godot applies to normals under a nonuniform
        // model transform. All directions below are in an orthonormal rope frame.
        NORMAL = normalize(transport(NORMAL, tangent) * scale_m);
        axis_view = mat3(normalize(MODELVIEW_MATRIX[0].xyz),
                         normalize(MODELVIEW_MATRIX[1].xyz),
                         normalize(MODELVIEW_MATRIX[2].xyz)) * tangent;
        float correction = 8.0 * dot(droop, droop) / chord;
        arc_m = chord*u + correction*u*(1.0 - 2.0*u + (4.0/3.0)*u*u);
        length_m = chord + correction/3.0;
        radius_m = (scale_m.x + scale_m.z) * 0.5;
    }
}
// Bounded, continuous manufacturing variation, seeded by physical length.
float splice_noise(float x) {
    float i=floor(x), f=fract(x);
    float a=fract((i*0.1031+0.17)*fract(i*0.1381+0.37)*31.713);
    float b=fract(((i+1.0)*0.1031+0.17)*fract((i+1.0)*0.1381+0.37)*31.713);
    return mix(a,b,f*f*(3.0-2.0*f));
}
void fragment() {
    float diameter = max(0.001, 2.0*radius_m);
    bool wire = line_type == 1;
    // The lay has real-world pitch, anchored at the standing end. Paying out
    // a line adds turns rather than stretching the entire rope texture.
    float pitch = diameter * (wire ? 9.5 : 7.2);
    float slub = splice_noise(arc_m/(diameter*3.8));
    float phase = 6.2831853 * (wire ? 6.0 : 3.0) * (UV.x - arc_m/pitch);
    phase += (slub-0.5)*(wire ? 0.08 : 0.62);
    float strand_lod = 1.0 - smoothstep(0.75, 2.8, fwidth(phase));
    // Yarns are counter-laid inside the large strands. Their twist must not
    // run in lockstep with the bright crests, which reads as a plastic screw.
    float fleece_phase = 6.2831853*(11.0*UV.x + arc_m/(pitch*0.63))
                         + 0.63*sin(phase) + 1.2*slub;
    float fleece_lod = 1.0 - smoothstep(0.7, 2.6, fwidth(fleece_phase));
    float strand = cos(phase)*strand_lod;
    float fleece = cos(fleece_phase)*fleece_lod;
    vec3 n = normalize(NORMAL);
    vec3 along = axis_view - n * dot(n, axis_view);
    float mantle = smoothstep(0.01, 0.35, dot(along, along));
    along *= inversesqrt(max(1e-7, dot(along, along)));
    vec3 around = cross(along, n);
    float valley = 0.5-0.5*cos(phase);
    float flank = sin(phase)*strand_lod*(wire ? 0.16 : (0.15+0.38*valley*valley));
    flank += (wire ? 0.0 : 0.075)*sin(fleece_phase)*fleece_lod;
    NORMAL = normalize(n + mantle * (around + 0.42*along) * flank);

    // Bound end serving to a few diameters. Preserve contact with the block,
    // rail or spar; the two endpoint centres never leave their rig anchors.
    float end_m = min(arc_m, length_m-arc_m);
    float serving = (wire ? 0.0 : 1.0) * (1.0-smoothstep(2.15,2.95,end_m/diameter));
    float wrap = 6.2831853*arc_m/(0.135*diameter);
    float wrap_lod = 1.0 - smoothstep(0.7, 2.7, fwidth(wrap));
    vec3 base = wire ? vec3(0.072,0.065,0.051) :
                 (line_type == 2 ? vec3(0.385,0.275,0.150) : vec3(0.255,0.164,0.085));
    base *= 1.0 + 0.11*strand - 0.13*pow(valley,4.0)*strand_lod
                    + (wire ? 0.0 : 0.065)*fleece + 0.115*(slub-0.5);
    base = mix(base, base*(0.53 + 0.055*cos(wrap)*wrap_lod), serving);
    float wet = clamp(wet_weather,0.0,1.0);
    ALBEDO = base * (1.0 - wet*(wire ? 0.08 : 0.24));
    ROUGHNESS = wire ? mix(0.62,0.45,wet) : mix(0.89,0.67,wet);
    METALLIC = wire ? 0.62 : 0.0;
    SPECULAR = wire ? 0.5 : 0.28;
}
