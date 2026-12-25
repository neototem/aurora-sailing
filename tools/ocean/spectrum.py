"""Generate periodic directional JONSWAP wave fields with deep water dispersion.
Two filtered volumes per cascade. Each pixel contains orbital displacement,
an instantaneous compression measure, local slopes and advected foam lifetime.
Only the first two scales carry substantial buoyancy.
"""
from pathlib import Path
import numpy as np
from scipy.fft import ifft2
from scipy.ndimage import gaussian_filter
import math
rng = np.random.default_rng(240917)
out=Path(__file__).resolve().parents[2]/'art'
NPI = math.pi*2
def cascade(index,n,side,frames,period,peak,low,high,rms,spread,direction,scale):
    k=np.fft.fftfreq(n,side/n)*NPI
    kx,kz=np.meshgrid(k,k)
    norm=np.hypot(kx,kz)
    norm[0,0]=.001
    nx=kx/norm
    nz=kz/norm
    freq=(9.81*norm)**.5
    k_peak=NPI/peak
    wp=(9.81*k_peak)**.5
    sig=np.where(freq<wp,.07,.09)
    edens=np.exp(-1.25*(k_peak/norm)**2)*norm**-4 * 2.6**np.exp(-.5*((freq-wp)/(wp*sig))**2)
    edens*=np.exp(-(norm/(NPI/low))**6 - (NPI/high/norm)**10)
    edens*=.035+np.maximum(0,nx*np.sin(direction)-nz*np.cos(direction))**spread
    edens[n//2,:]=edens[:,n//2]=0
    spectrum=(rng.normal(size=(n,n))+1j*rng.normal(size=(n,n)))*np.sqrt(edens)
    spectrum*=n*n*rms*np.sqrt(2./np.sum(np.abs(spectrum)**2))
    omega=NPI*np.round(freq*period/NPI)/frames
    op=np.stack([np.ones_like(freq),1j*nx,1j*nz,1j*kx,1j*kz,-kx*nx,-kz*nz,-kx*nz])
    disp=np.zeros((frames,n,n,4),'uint8')
    normal=disp.copy()
    foams=np.zeros((frames,n,n))
    cap=scale
    for frame in range(frames):
        h,dx,dz,hx,hz,dxx,dzz,dxz=ifft2(op*(spectrum*np.exp(-1j*omega*frame)),workers=2).real
        disp[frame,:,:,0:3]=np.clip(np.stack([dx,h,dz],-1)*(127.5/cap)+127.5,0,255)
        jac=(1+dxx)*(1+dzz)-dxz*dxz
        disp[frame,:,:,3]=np.clip(128+(1-jac)*285,0,255)
        normal[frame,:,:,0]=np.clip(127.5+hx*332,0,255)
        normal[frame,:,:,1]=np.clip(127.5+hz*332,0,255)
        normal[frame,:,:,2]=np.clip(128+(dxx-dzz)*280,0,255)
        foams[frame]=np.clip((.79-jac)*6.85,0,1)
    last=np.zeros_like(h)
    for f in range(-frames,frames):
        i=f%frames
        last=np.maximum(foams[i],gaussian_filter(last,.424,mode='wrap')*np.exp(-period/frames*.93))
        if f>=0:normal[i,:,:,3]=last*255
    print('cascade',index,'rms',h.std(),'heights',h.min(),h.max(),'gradient',hx.std(),hz.std(),'compression',jac.min(),jac.max(),'foam',normal[:,:,:,3].mean())
    with open(out/('ocean%d.bin'%index),'wb') as f:
        f.write(disp.tobytes()); f.write(normal.tobytes())
cascade(0,160,208,170,36.0,51,11.3,133,.668,6,-.57,3.24)
cascade(1,160,42,102,12.44,11.9,1.58,15.5,.188,4.2,-.12,.868)
cascade(2,128,7.872,76,4.97,1.98,.23,2.65,.0312,3,-.381,.159)
