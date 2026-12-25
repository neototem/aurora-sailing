#ifndef AURORA_WATER_OPTICS
#define AURORA_WATER_OPTICS
#define AURORA_WATER_OPTICS_LIT

// Linear radiance throughout. Distances are metres, +Y is up. The ocean
// remains opaque: no screen read, extra camera, seabed or refraction pass.
// This layer describes a mixed surface volume, not the air/water boundary.

// Broad, world-anchored water parcels, not screen- or boat-locked noise.
// This can be evaluated in vertex() and interpolated. Wake aeration is the
// existing *subsurface* envelope, not the white-film coverage.
float aurora_parcel_loading(vec3 phases, float storminess, float aeration) {
    float meander = sin(phases.x + 1.7);
    float parcel = 0.5 + 0.30 * sin(phases.y + 1.14 * meander)
                       + 0.20 * sin(phases.z - 1.63 * meander);
    float rough = smoothstep(0.0, 1.0, storminess);
    float water_mass = mix(0.026, 0.21, parcel) + rough * (0.27 + 0.16 * parcel);
    return clamp(water_mass + 0.37 * clamp(aeration, 0.0, 1.0), 0.0, 1.0);
}

// Original/metre-coordinate form for scenes without floating origin.
float aurora_suspended_matter(vec2 world_xz, float storminess, float aeration) {
    vec3 phase = vec3(dot(world_xz,vec2(0.018,-0.012)),dot(world_xz,vec2(0.047,0.023)),
                      dot(world_xz,vec2(-0.019,0.057)));
    return aurora_parcel_loading(phase,storminess,aeration);
}

// Reconciled ocean's detail_origin is the cumulative world shift modulo
// 10,000 m. Integer spatial harmonics preserve the parcel through both a
// 1 km origin shift and the 10 km wrap. No large single-precision position.
float aurora_suspended_matter_rebased(vec2 local_xz, vec2 origin_mod_10km,
                                      float storminess, float aeration) {
    vec2 q = (local_xz + origin_mod_10km)*(6.28318530718/10000.0);
    return aurora_parcel_loading(vec3(dot(q,vec2(29.0,-19.0)),dot(q,vec2(75.0,37.0)),
                                      dot(q,vec2(-30.0,91.0))),storminess,aeration);
}

// Broad-band effective extinction, m^-1. Red water absorption dominates in
// clear water; particles add a flatter, slightly green-favouring extinction.
// Art-directed offshore values, not measurements for a geographic location.
vec3 aurora_extinction(float particles) {
    return vec3(0.295, 0.095, 0.062) + clamp(particles, 0.0, 1.0) * vec3(0.28, 0.24, 0.31);
}

// Snell's law: grazing rays in the air never become horizontal in water.
// Using NoV directly as the underwater cosine would erase shallow objects.
float aurora_cos_water(float cosine_air) {
    float c = clamp(cosine_air, 0.0, 1.0);
    return sqrt(1.0 - (1.0 - c*c) / (1.339 * 1.339));
}

// Transfer local/object contrast to just underneath the surface. Entry
// illumination and exit path are distinct. exit_m is an ACTUAL refracted
// world-space length from the host (including its tilted wave normal).
// No Fresnel, foam, horizon haze or RGB-to-sRGB conversion in this helper.
vec3 aurora_submerged_contrast(float depth_m, float exit_m, float sun_y, float storminess, float particles) {
    float depth = max(0.0, depth_m);
    float day = smoothstep(-0.10, 0.54, sun_y);
    float overcast = smoothstep(0.0, 1.0, storminess);
    // Diffuse skylight reaches the parcel when the direct sun is low/hidden.
    float direct_fraction = (1.0 - overcast) * day * 0.82;
    float incident_path = depth * mix(1.19, 1.0 / aurora_cos_water(sun_y), direct_fraction);
    vec3 trans = exp(-aurora_extinction(particles) * (incident_path + max(0.0, exit_m)));
    return trans * mix(0.43, 1.0, day) * mix(1.0, 0.65, overcast);
}

// The offscreen fish atlas stores DAY pigment, not emitted radiance. Under
// moonlight reduce its recovered contrast before foam/specular/glare are mixed.
vec3 aurora_submerged_contrast_lit(float depth_m, float exit_m, float key_y,
        float storminess, float particles, float night_amount) {
    return aurora_submerged_contrast(depth_m,exit_m,key_y,storminess,particles)
        * mix(vec3(1.0),vec3(0.010,0.021,0.041),clamp(night_amount,0.0,1.0));
}

// Homogeneous thin-layer solution: L_out = L_below*T + S*(1-T).
// The incoming deep body term retains the existing moving crest lighting;
// the local saturated scatter source is b/sigma times available daylight.
// Supply *only* body radiance, before sky, mirror, glint, foam and haze.
vec3 aurora_water_body_lit(vec3 body, float NoV, float NoL, float sun_y,
                       float storminess, float particles, float near_weight, float night_amount) {
    float near_mix = clamp(near_weight, 0.0, 1.0);
    if (near_mix <= 0.0) { return body; }
    float p = clamp(particles, 0.0, 1.0);
    float rough = smoothstep(0.0, 1.0, storminess);
    float day = smoothstep(-0.10, 0.59, sun_y);
    vec3 sigma = aurora_extinction(p);
    float layer_m = (1.35 + 1.9*p) / aurora_cos_water(NoV);
    vec3 trans = exp(-sigma * layer_m);
    vec3 back_scatter = vec3(0.010, 0.026, 0.038) + p*vec3(0.098, 0.124, 0.093);
    // Low sun suppresses cyan: shafts on the tilted crests receive a small,
    // warm direct contribution while a squall is dominated by diffuse sky.
    vec3 diffuse = mix(vec3(0.064,0.077,0.091), vec3(0.112,0.157,0.194), day);
    diffuse *= mix(1.0, 0.68, rough);
    vec3 direct = mix(vec3(0.22,0.112,0.055), vec3(0.20,0.20,0.17), day);
    direct *= day * (1.0-rough) * clamp(NoL,0.0,1.0);
    vec3 source = (diffuse + direct) * back_scatter / sigma;
    // The host has ALREADY graded incoming body radiance for night. Scale
    // only new optical in-scatter, never the host's sky, lamps or water twice.
    source *= mix(vec3(1.0),vec3(0.031,0.056,0.083),clamp(night_amount,0.0,1.0));
    return mix(body, body * trans + source * (vec3(1.0)-trans), near_mix);
}

// Stable daytime API, including the original verified A/B captures.
vec3 aurora_water_body(vec3 body, float NoV, float NoL, float sun_y,
                       float storminess, float particles, float near_weight) {
    return aurora_water_body_lit(body,NoV,NoL,sun_y,storminess,particles,near_weight,0.0);
}

#endif
