#!/usr/bin/env python3
"""Original air/water/wood transients, synthesized from noise and damped modes.
Run from any directory. No input recordings, generator service or runtime DSP.
"""
import math, random, struct, sys, wave, io
from pathlib import Path
OUT = Path(__file__).resolve().parents[2]/"art"/"audio"/"station_foley"
SR = 24000
def make(kind, duration, seed):
    rng = random.Random(seed)
    slugs = [(at, rng.uniform(225,880), rng.uniform(.23,.7)) for at in (.014,.033,.054,.071,.098,.143,.181,.215)]
    # Slightly irregular alternating slip under the line rather than a pitched oscillator.
    rubs=[]; at=.009
    while at<duration-.01:
        rubs.append((at,rng.uniform(.35,.95))); at+=rng.uniform(.010,.029)
    samples=[]; lp=slow=0.
    for i in range(round(SR*duration)):
        t=i/SR; noise=rng.uniform(-1,1)
        lp+=.34*(noise-lp); slow+=.078*(lp-slow); band=lp-slow
        if kind=="brake":
            x=sum((.6*math.exp(-u*95)*math.sin(math.tau*265*u)+.20*math.exp(-u*120)*math.sin(math.tau*633*u)+.35*band*math.exp(-u*170))*g for u,g in [(t,1),(t-.009,.48)] if u>=0)
        elif kind=="spout":
            x=sum(g*math.exp(-u*92)*(band+math.sin(math.tau*(f*u+390*u*u))) for at,f,g in slugs if 0<=(u:=t-at)<.07)
            x+=.58*slow*math.sin(math.pi*t/duration)**1.8
        else:
            x=(band*1.3+slow*.9)*sum(g*math.exp(-u*100) for at,g in rubs if 0<=(u:=t-at)<.06)
            if kind=="slip":
                x+=.25*math.exp(-t*20)*math.sin(math.tau*(138*t-90*t*t))
        samples.append(x*min(1,t/.0014,(duration-t)/.008))
    scale=23000/max(abs(x) for x in samples)
    raw=struct.pack("<"+"h"*len(samples),*(round(x*scale) for x in samples))
    out=io.BytesIO()
    with wave.open(out,"wb") as w:
        w.setparams((1,2,SR,0,"NONE","not compressed")); w.writeframes(raw)
    return out.getvalue()
if __name__=="__main__":
    for i,(kind,dur) in enumerate([("brake",.105),("spout",.278),("haul",.261),("slip",.191)]):
        path=OUT/(kind+".wav"); data=make(kind,dur,82411+i)
        if "--check" in sys.argv:
            if path.read_bytes()!=data:raise SystemExit("Mismatched "+str(path))
        else:
            OUT.mkdir(exist_ok=True,parents=True);path.write_bytes(data)
    print("4 deterministic original contact waveforms OK")
