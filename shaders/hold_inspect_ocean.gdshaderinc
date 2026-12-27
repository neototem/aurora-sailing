// Ship-frame metres. Hold: hold_architecture/hold_reference.json. Shaft:
// tools/blender/hold_inspection/hatch.py in the companion hatch branch.
// Station pair = (longitudinal z, unscaled half-breadth at the chine).
const vec2 HOLD_INSPECT_STATIONS[12] = {
 vec2(-8.70,0.25), vec2(-8.00,0.49), vec2(-7.00,0.73), vec2(-6.00,1.02),
 vec2(-4.00,1.42), vec2(-2.00,1.72), vec2(0.00,1.99), vec2(2.00,2.21),
 vec2(4.00,2.10), vec2(6.00,1.73), vec2(7.00,1.44), vec2(8.10,1.04)
};

bool aurora_hold_inspect_contains(vec3 p) {
 // Above the compartment roof, only the genuine timber-shaft aperture.
 // An overtopping crest at/above the lip is real exterior sea; never kill it.
 if (p.y > 1.05) {
  // 32 mm shaft timbers below the 75 mm frame; shoulders meet at 1.592.
  // Z0/Z1 are the same 29th/31st original deck stations as the mesh.
  float z0 = -11.32 + 29.0*21.5/53.0;
  float z1 = -11.32 + 31.0*21.5/53.0;
  if (p.y < 1.592) {
   return abs(p.x) <= 0.509 && p.z >= z0-0.0045 && p.z <= z1+0.0045;
  }
  // Rectangular inner aperture, including the straight inner cheek; even
  // at the top bevel it is strictly inside the opening. At the highest
  // point of the real lip (1.772), exterior water must remain renderable.
  return p.y < 1.772 && abs(p.x) <= 0.4975 && p.z >= z0+0.0165 && p.z <= z1-0.0165;
 }
 if (p.y < -1.40 || p.z < -8.70 || p.z > 8.10) { return false; }
 // Upper bound search in four steps, valid for either end station as well.
 int lo = 0;
 int hi = 11;
 for (int k = 0; k < 4; k++) {
  int mid = (lo+hi)/2;
  if (p.z < HOLD_INSPECT_STATIONS[mid].x) { hi=mid; } else { lo=mid; }
 }
 vec2 a = HOLD_INSPECT_STATIONS[lo];
 vec2 b = HOLD_INSPECT_STATIONS[hi];
 float breadth = mix(a.y,b.y,(p.z-a.x)/(b.x-a.x)) * (53.0/52.646);
 float v = clamp((p.y+1.40)/0.70,0.0,1.0);
 return abs(p.x) <= breadth*v;
}
