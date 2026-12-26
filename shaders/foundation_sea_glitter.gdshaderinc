// Wind waves below a pixel still reflect the sun. Keep the missing distribution
// in the glint rather than turning a rough sea into a polished mirror at range.
// Measured central covariance of normalized RG after *trilinear* filtering,
// including the time dimension of the actual checked-in periodic FFT volumes.
// Packed xx, zz, xz in the fixed spectral axes (not the boat or camera axes).
const vec3 SEA_SLOPE_A = vec3(.009900310,.016970585,.008013958);
const vec3 SEA_SLOPE_B = vec3(.012834897,.044064886,.003020248);
const vec3 SEA_SLOPE_C = vec3(.018284780,.033663290,.009919722);

vec3 sea_glitter_width(vec3 gain, vec3 retained, float floor_width) {
    // Filtering amplitude by w leaves w² of its variance. The three spectra
    // were independently authored; a slick damps only the capillary field.
    vec3 missing = gain*gain*(vec3(1.)-retained*retained);
    vec3 covariance = SEA_SLOPE_A*missing.x + SEA_SLOPE_B*missing.y + SEA_SLOPE_C*missing.z;
    // GGX has no finite second moment. Match the median slope radius of
    // a Gaussian wave population rather than calling GGX variance finite:
    // 2 ln 2 in normalized axes. Add an independent isotropic lobe floor.
    return vec3(floor_width,floor_width,0.) + 1.38629436*covariance;
}

float sea_glitter_ndf(vec3 normal, vec3 half_dir, vec3 width) {
    // Tangent X and Z follow the world-space spectra even when the player
    // turns. The ocean's analytic normals always have positive Y.
    vec3 tx = normalize(vec3(normal.y,-normal.x,0.));
    vec3 tz = cross(tx,normal);
    vec2 h = vec2(dot(half_dir,tx),dot(half_dir,tz));
    float nz = dot(normal,half_dir);
    if(nz<=0.) { return 0.; }
    float det = width.x*width.y-width.z*width.z;
    float q = nz*nz + (width.y*h.x*h.x+width.x*h.y*h.y-2.*width.z*h.x*h.y)/det;
    return 1./(3.14159265*sqrt(det)*q*q);
}
