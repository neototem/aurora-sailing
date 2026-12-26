"""Offline numerical QA for the High ocean glint. Python 3, NumPy, C++11 compiler.
Run from anywhere: python3 tools/qa/sea_glitter_spectrum.py
Compiles the production equations as scalar C++/float, not as a Godot renderer.
"""
from pathlib import Path
import ctypes as ct
import os
import subprocess
import tempfile

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
CPP = r'''
#include <cmath>
struct vec2 { float x,y; vec2(float a,float b):x(a),y(b){} };
struct vec3 {
 float x,y,z;
 vec3(float a,float b,float c):x(a),y(b),z(c){}
 explicit vec3(float a):x(a),y(a),z(a){}
};
vec3 operator+(vec3 a,vec3 b){return vec3(a.x+b.x,a.y+b.y,a.z+b.z);}
vec3 operator-(vec3 a,vec3 b){return vec3(a.x-b.x,a.y-b.y,a.z-b.z);}
vec3 operator*(vec3 a,vec3 b){return vec3(a.x*b.x,a.y*b.y,a.z*b.z);}
vec3 operator*(vec3 a,float b){return a*vec3(b);}
vec3 operator*(float b,vec3 a){return a*b;}
float dot(vec3 a,vec3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
vec3 normalize(vec3 a){return a*(1.f/std::sqrt(dot(a,a)));}
vec3 cross(vec3 a,vec3 b){return vec3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x);}
#include "foundation_sea_glitter.gdshaderinc"
vec3 load(const float* p){return vec3(p[0],p[1],p[2]);}
extern "C" void width(const float* g,const float* r,float f,float* out){
 vec3 s=sea_glitter_width(load(g),load(r),f); out[0]=s.x;out[1]=s.y;out[2]=s.z;
}
extern "C" void ndf(const float* n,const float* hs,int count,const float* w,float* out){
 for(int i=0;i<count;i++)out[i]=sea_glitter_ndf(load(n),load(hs+3*i),load(w));
}
'''

def measured_covariance(index, size, frames):
    """Exact central moments of trilinear RG at uniform space/time coordinates.
    Integrating a pair of adjacent linearly blended voxels gives the kernel
    [1/6, 2/3, 1/6]. The period wraps at BOTH spatial and temporal edges.
    """
    f = ROOT / 'art' / f'ocean{index}.bin'
    assert f.stat().st_size == 2*frames*size*size*4, f
    x = np.memmap(f, dtype='uint8', mode='r', shape=(2,frames,size,size,4))[1,...,:2].astype('float32') / 255
    x -= x.mean(axis=(0,1,2), dtype='float64').astype('float32')
    k = x
    for axis in (0,1,2):
        k = (4*k + np.roll(k, 1, axis=axis) + np.roll(k, -1, axis=axis)) / 6
    return np.array([(x[...,i]*k[...,j]).mean(dtype='float64') for i,j in [(0,0),(1,1),(0,1)]])

def run():
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / 'probe.cpp'; so = Path(tmp) / 'probe.so'
        src.write_text(CPP)
        subprocess.run([os.environ.get('CXX','c++'), '-std=c++11','-O2','-shared','-fPIC',
                        '-I', str(ROOT / 'shaders'), str(src), '-o',str(so)],check=True)
        lib = ct.CDLL(str(so))
        fp = np.ctypeslib.ndpointer(dtype='float32', flags='C_CONTIGUOUS')
        lib.width.argtypes=[fp,fp,ct.c_float,fp]; lib.width.restype=None
        lib.ndf.argtypes=[fp,fp,ct.c_int,fp,fp]; lib.ndf.restype=None
        def v(x): return np.ascontiguousarray(x,dtype='float32')
        def width(gain,keep,floor):
            result=np.zeros(3,dtype='float32')
            lib.width(v(gain),v(keep),floor,result)
            return result
        def ndf(normal,half,w):
            h = v(half).reshape(-1,3); result=np.zeros(len(h),dtype='float32')
            lib.ndf(v(normal),h,len(h),v(w),result)
            return result
        moments=np.array([measured_covariance(i,n,t) for i,(n,t) in enumerate([(160,170),(160,102),(128,76)])])
        for i, m in enumerate(moments):
            np.testing.assert_allclose(width(np.eye(3)[i],[0]*3,0),2*np.log(2)*m,rtol=2e-6)
        # Across a band's transition (including wake damping and interpolated breaking),
        # resolved + transferred covariance must reconstruct the measured full budget.
        closure=0.; count=0; floor=.000395
        for sea in [.274, 1., 2.34]:
            amp=np.array([sea,.18+.797*sea**.862,.11+.774*np.sqrt(sea)])
            for slick in [.66,1.]:
                for scale in [1.303-.319*1.26,1.303,1.303+.185*1.26]:
                    gain=amp*np.array([.868,.727,.53*slick])/scale
                    for mix in np.linspace(0,1,41):
                        retained=np.array([mix**.5, mix, mix**2])
                        w=width(gain,retained,floor)
                        full=(gain**2) @ moments
                        recovered=((gain*retained)**2) @ moments+(w-[floor,floor,0])/(2*np.log(2))
                        closure=max(closure,max(abs(recovered/full-1)))
                        assert w[0]*w[1]>w[2]**2, (sea,slick,mix,w)
                        count+=1
        assert closure<2e-6, closure
        # Integrate production D(h) * cos(theta) over the upper hemisphere with
        # independent spherical quadrature: the lobe may widen/turn, not gain light.
        # Legendre nodes in cos(theta), uniform azimuth.
        roots,weights=np.polynomial.legendre.leggauss(300)
        mu=(roots+1)/2; phi=np.arange(192)*(2*np.pi/192)
        xx=np.sqrt(1-mu[:,None]**2)*np.cos(phi)
        zz=np.sqrt(1-mu[:,None]**2)*np.sin(phi)
        hs=np.stack([xx,np.broadcast_to(mu[:,None],xx.shape),zz],axis=-1)
        worst=0.
        for gain,keep in [([1,1,1],[1,1,1]),([.8,.7,.5],[.63,.22,0]),([2.,1.3,.61],[0,0,0])]:
            w=width(gain,keep,floor)
            result=ndf([0,1,0],hs,w).reshape(xx.shape)
            integral=np.sum(result*(weights*mu)[:,None])*np.pi/192
            worst=max(worst,abs(integral-1))
        assert worst<1e-4,worst
        # World-plane covariance must rotate with a tilted facet, not with the camera.
        w=width([.8,.7,.5],[0,0,0],floor)
        n=np.array([.29,.88,-.37]); n/=np.linalg.norm(n)
        tx=np.array([n[1],-n[0],0.]); tx/=np.linalg.norm(tx); tz=np.cross(tx,n)
        local=np.array([[.09,1,.23],[.09,1,-.23],[-.09,1,.23],[.1,.8,.5]])
        local/=np.linalg.norm(local,axis=1)[:,None]
        tilted=local[:,0,None]*tx+local[:,1,None]*n+local[:,2,None]*tz
        a=ndf(n,tilted,w); b=ndf([0,1,0],local,w)
        np.testing.assert_allclose(a,b,rtol=2e-6); assert a[0]>a[1] and np.isclose(a[1],a[2])
        assert ndf(n,[-n],w)[0]==0.
        # With every band resolved, compare to the reference's isotropic analytic NDF.
        h=v(local); wi=width([.8,.7,.5],[1,1,1],floor)
        expected=floor/(np.pi*(1-(1-floor)*h[:,1].astype('float64')**2)**2)
        np.testing.assert_allclose(ndf([0,1,0],h,wi),expected,rtol=3e-5)
        print('Trilinear RG slope covariance [xx zz xz] per cascade:\n',moments)
        print(f'PASS {count} spectral budgets; max relative closure error {closure:.3g}; '
              f'projected NDF integral max error {worst:.3g}; tilt/handedness, dry side and near-field passed.')
        for sea in [.274,1.,2.34]:
            g=np.array([sea,.18+.797*sea**.862,.11+.774*np.sqrt(sea)])*[.868,.727,.53]/1.303
            w=width(g,[0,0,0],floor); eig=np.linalg.eigvalsh([[w[0],w[2]],[w[2],w[1]]])
            print(f'Fully unresolved sea={sea}: principal median slope radii {np.sqrt(eig)}')
if __name__=='__main__': run()
