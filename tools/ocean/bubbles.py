"""Tiled 1 m optical response of entrained air. All values are linear.
R Fresnel rim and glints, G occlusion, B smaller beads, A breakup.
No opaque sprite. The game supplies depth, advection and air volume.
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter

N = 768
rng = np.random.default_rng(918714)
sheet = np.zeros((N, N, 4), dtype=np.float32)
def eddies(sigma):
    band = gaussian_filter(rng.normal(size=(N, N)), sigma, mode='wrap')
    return (band - band.mean()) / band.std()
sheet[:, :, 3] = np.clip(.5 + .147*eddies(16.) + .102*eddies(6.) + .07*eddies(2.), 0, 1)
for group, count in enumerate([4200, 14800]):
    for _ in range(count):
        y,x = rng.uniform(0, N, 2)
        breakup = sheet[int(y), int(x), 3]
        if breakup < rng.uniform(0., .74):
            continue
        r = np.clip(rng.lognormal(.88,.61),1.25,9.3) if group==0 else rng.uniform(.58,2.42)
        edge = int(np.ceil(r+1))
        j,i = np.mgrid[-edge:edge+1,-edge:edge+1]
        xx, yy = (i+int(x)-x)/r, (j+int(y)-y)/r
        rad = np.hypot(xx, yy)
        weight = np.clip(.5+(1.-rad)*r,0.,1.)
        rim = np.exp(-((rad-.806)*min(9.,r*1.31))**2)
        glint = np.exp(-((xx+.31)**2+(yy+.445)**2)*min(37.,r*6.))
        opposite = np.exp(-((xx-.38)**2+(yy-.57)**2)*9.)
        i, j = (i+int(x))%N,(j+int(y))%N
        if group==0:
            bright = np.clip(rim*.67+glint*.98+opposite*.36,0.,1.)*weight
            sheet[j,i,0] = np.maximum(sheet[j,i,0],bright)
            sheet[j,i,1] = np.maximum(sheet[j,i,1],weight*(1.-bright))
        else:
            sheet[j,i,2] = np.maximum(sheet[j,i,2],weight*(.29+.47*rim+.23*glint))
path = Path(__file__).resolve().parents[2]/'art'/'air_response.bin'
np.round(sheet*255.).astype('uint8').tofile(path)
print(path, path.stat().st_size, sheet.mean((0,1)))
