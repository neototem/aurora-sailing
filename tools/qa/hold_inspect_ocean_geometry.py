"""Run: python3 tools/qa/hold_inspect_ocean_geometry.py [--shell /tmp/tri.bin].
CPU evidence only. Compiles the unmodified scalar shader predicate with c++ and
checks against the independent JSON + interpolation oracle, not a screenshot.
Optional baked triangles: use tools/qa/hold_architecture/export_hold_shell.gd.
"""
import argparse
import ctypes as C
import json
from pathlib import Path
import subprocess
import tempfile

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
QA = ROOT / "tools/qa"
HELPER = ROOT / "shaders/hold_inspect_ocean.gdshaderinc"
S = json.loads((QA/"hold_architecture/hold_reference.json").read_text())
Z = np.array(S["z_m"])
F = S["half_breadth_factor"]
B = np.array(S["unscaled_chine_half_breadth_m"]) * F["numerator"] / F["denominator"]
I, K, R = (S[k] for k in ("y_invert_m", "y_chine_m", "y_roof_m"))
Z0, Z1 = -11.32 + np.array([29, 31]) * 21.5 / 53
# Inner sides of the two actual Blender timber boxes, not the lid bounds.
def oracle(p):
    x,y,z = p.T
    b = np.interp(z,Z,B) * np.clip((y-I)/(K-I),0,1)
    hold = (z>=Z[0]) & (z<=Z[-1]) & (y>=I) & (y<=R) & (abs(x)<=b)
    lower = (y>R) & (y<1.682-.18/2) & (abs(x)<=.525-.032/2) & (z>=Z0-.021+.033/2) & (z<=Z1+.021-.033/2)
    upper = (y>=1.682-.18/2) & (y<1.682+.18/2) & (abs(x)<=.535-.075/2) & (z>=Z0-.021+.075/2) & (z<=Z1+.021-.075/2)
    return hold | lower | upper

def samples(rng):
    a = [rng.uniform([-3,-2,-10],[3,2,10],(90000,3)),
         rng.uniform([-.65,1.,.25],[.65,1.9,1.5],(50000,3))]
    # Probe the V chine, station interpolation, and both sides of each wall
    # 2 mm apart on EVERY span, including every station/edge neighborhood.
    for z in np.unique(np.r_[np.linspace(Z[0]+.0002,Z[-1]-.0002,231),Z-.0003,Z+.0003]):
        for y in [I+.0004,-1.21,-.955,K-.0004,K+.0004,0,R-.0004]:
            b=np.interp(z,Z,B)*np.clip((y-I)/(K-I),0,1)
            a.append([[sgn*(b+d),y,z] for d in [-.001,.001] for sgn in [-1,1]])
    # Below bilge/above roof, shaft versus deck, top versus overtopped lip,
    # including heel-dependent setup, tested well inside/outside f32 tolerance.
    for y in [I-.001,I+.001,R-.001,R+.001,1.591,1.593,1.771,1.773,1.9,2.5]:
        a.append([[x,y,z] for x in [0,.4965,.4985,.508,.51,.65,1.09]
                     for z in [Z0-.0055,Z0-.0035,Z0+.0155,Z0+.0175,(Z0+Z1)/2,Z1-.0175,Z1+.0055]])
    return np.ascontiguousarray(np.concatenate(a),dtype=np.float32)

CPP_HEAD = r"""
#include <algorithm>
#include <cmath>
using std::abs;
struct vec2 {float x,y; constexpr vec2(float a,float b):x(a),y(b){}};
struct vec3 {float x,y,z;};
float mix(float a,float b,float t){return a*(1.f-t)+b*t;}
float clamp(float x,float a,float b){return std::clamp(x,a,b);}
"""
CPP_TAIL = r"""
extern "C" void run_mask(const float *p, unsigned char *out,int n){
 for(int i=0;i<n;i++)out[i]=aurora_hold_inspect_contains({p[3*i],p[3*i+1],p[3*i+2]});
}
"""

def rotation(axis,t):
    a=np.eye(3); j,k=(axis+1)%3,(axis+2)%3
    a[j,j]=a[k,k]=np.cos(t); a[j,k]=-np.sin(t); a[k,j]=np.sin(t)
    return a

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shell",type=Path); args=parser.parse_args()
    rng=np.random.default_rng(4072); points=samples(rng)
    with tempfile.TemporaryDirectory() as d:
        so=Path(d)/"mask.so"
        subprocess.run(["c++","-std=c++17","-O2","-fsingle-precision-constant","-shared","-fPIC","-x","c++","-","-o",str(so)],
                       input=CPP_HEAD+HELPER.read_text()+CPP_TAIL,text=True,check=True)
        fn=C.CDLL(str(so)).run_mask
        fn.argtypes=[C.c_void_p,C.c_void_p,C.c_int];fn.restype=None
        def actual(p):
            p=np.ascontiguousarray(p,dtype=np.float32); result=np.empty(len(p),dtype=np.uint8)
            fn(p.ctypes.data,result.ctypes.data,len(p));return result.astype(bool)
        def verify(p):
            got=actual(p); want=oracle(p.astype(float));bad=np.flatnonzero(got!=want)
            assert not len(bad), (len(bad),p[bad[:8]])
            return got
        good=verify(points)
        print(f"production predicate {len(points)} probes; clipped {sum(good)}, retained {sum(~good)}")
        # Transform the actual displaced points, not their flat grid. Include 1-km
        # rebases and a 3-axis rotation. Compare the original, known ship coordinates;
        # use deliberate margin since a float32 world subtraction loses ~0.1 mm at 1km.
        witnesses=np.array([[.1,-.6,.8],[.3,1.35,.84],[.25,1.767,.84],[.2,1.775,.84],
                            [.505,1.6,.84],[.505,1.4,.84],[1.85,-.9,2.1],[1.2,-.9,2.1],
                            [.66,0,-8.29],[0,.9,-8.71],[0,-1.41,.84],[0,3.25,.84]],float)
        n=0
        for pitch in [-.6,0,.51]:
            for heel in [-.8,-.31,0,.69]:
                for yaw in [-2.8,.25,2.69]:
                    rot=rotation(1,yaw)@rotation(0,pitch)@rotation(2,heel)
                    for org in [[1022,1.8,-1009],[22,1.8,-9]]:
                        world=(witnesses@rot.T+org).astype('f')
                        inv_translation=(-rot.T@org).astype('f')
                        local=world@rot.astype('f')+inv_translation
                        got=actual(local);ref=oracle(witnesses)
                        assert np.array_equal(ref,got)
                        # Same near gate as production shader; should never cull a valid
                        # inside point even at hard inclinations and the terminal stations.
                        assert np.all(np.sum((world[got][:,[0,2]]-np.array(org)[[0,2]])**2,axis=1)<144.)
                        n+=len(world)
        print("pose/rebase, gate and overtop witnesses:",n)
    if args.shell:
        from hold_architecture.hold_sections import shell_from_asset,clearance
        tri=np.fromfile(args.shell,dtype="<f4").reshape(-1,3,3).astype(float)
        shell,_=shell_from_asset(tri,(ROOT/"tools/hull/loft.mjs").read_text())
        assert len(shell)==5984
        for side in clearance(shell,Z,B,I,K,R):
            print("baked plating containment:",side)
            assert side["min_lateral_clearance_m"]>.137

if __name__=="__main__":main()
