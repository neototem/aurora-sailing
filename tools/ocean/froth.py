from pathlib import Path
# Seamless procedural capillary slopes, foam veins and bubbles
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
rng=np.random.default_rng(9187)
n=768
def norm(x):return (x-x.mean())/x.std()
def band(a,b):
 return norm(gaussian_filter(rng.normal(size=(n,n)),[a,b],mode='wrap'))
micro=band(1.7,3.7)+.64*band(.87,1.4)+1.7*band(4.1,7.1)
def grad(i):return norm(np.roll(micro,1,i)-np.roll(micro,-1,i))
def worley(c):
 q=np.indices((n,n)).reshape(2,-1).T/n
 d=cKDTree(rng.random((c,2)),boxsize=1.).query(q,k=2)[0]
 return norm((d[:,1]-d[:,0]).reshape(n,n))
vein=norm(-worley(1300)-.78*worley(6500)+.29*band(.17,.17)-.42*worley(17300))
foam=norm(.42*band(1.5,1.9)+.62*band(4.5,5.)+band(19,16)+.24*band(.47,.96))
np.clip(127.5+np.stack([grad(1),grad(0),vein,foam],-1)*43,0,255).astype('uint8').tofile(Path(__file__).resolve().parents[2]/'art'/'froth.bin')
