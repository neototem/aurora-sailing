"""Bake original, non-musical boot/wood contact noise for Aurora. No external samples.
Usage: python3 tools/foley/deck_contacts.py [--check]
All output is deterministic mono PCM16. No per-frame sample synthesis in the game.
"""
from pathlib import Path
from random import Random
from math import sin, cos, exp, pi
import io, struct, sys, wave
RATE = 24000
ROOT = Path(__file__).resolve().parents[2] / "art/audio/deck_foley"

def env(t, attack, decay):
    return (1.0 - exp(-max(t, 0.0)/attack)) * exp(-max(t, 0.0)/decay) if t > 0 else 0.0

def render(seed, film):
    r = Random(seed)
    duration = r.uniform(.178, .225) if not film else r.uniform(.132, .174)
    toe = r.uniform(.033, .056)
    low = hi = slip = old = 0.
    out, modes = [], []
    # Short lossy wood modes: noisy impact excites each broad resonance, no sustained pitch.
    for lo, hi_hz, ms, weight in [(85,139,.026,.21),(169,249,.018,.15),
                                   (283,422,.015,.10),(470,720,.009,.059)]:
        f = r.uniform(lo,hi_hz)
        decay = exp(-1/(RATE*ms*r.uniform(.80,1.2)))
        modes.append([2*decay*cos(2*pi*f/RATE),-decay*decay,0.,0.,weight*sin(2*pi*f/RATE)])
    flecks=[(r.uniform(.019,.100),r.uniform(.0006,.0018),r.uniform(.08,.20)) for _ in range(14)]
    for i in range(round(duration*RATE)):
        t = i/RATE
        n = r.uniform(-1.,1.)
        low += .12*(n-low); hi += .48*(n-hi)
        band = hi-low
        attack = env(t,.0008,.0058) + .48*env(t-toe,.0018,.009)
        if not film:
            raw = attack*n
            body = 0.
            for m in modes:
                y = m[0]*m[2]+m[1]*m[3]+raw
                m[3],m[2]=m[2],y
                body += y*m[4]
            slip += .25*(band-slip)
            y=.72*body + .66*band*attack + .15*slip*env(t-toe,.006,.025)
        else:
            # Thin displaced film, not a deep-water puddle: a broad shff and a
            # handful of nonperiodic tiny release bursts above the shoe impact.
            texture = sum(a*env(t-s,.00025,d) for s,d,a in flecks if t>s)
            y=(n-hi)*(.4*env(t,.0018,.015)+.58*env(t-toe,.004,.025)+texture)
            y+=.31*band*env(t-toe,.002,.034)
        # DC blocker, click-free tail and exactly silent file endpoints.
        dc_free=y-old+.987*slip if film else y
        if film: slip,old=dc_free,y
        y=dc_free*min(1.,t/.001)*min(1.,max(0.,duration-t-.0001)/.012)
        out.append(y)
    # Equal peak is intentional; contact speed and wetness control gain in game.
    k=(.60 if film else .72)/max(abs(v) for v in out)
    samples = [round(v*k*32767) for v in out]
    samples[0]=samples[-1]=0
    mem=io.BytesIO()
    with wave.open(mem,'wb') as w:
        w.setparams((1,2,RATE,0,'NONE','not compressed'))
        w.writeframes(struct.pack('<%dh'%len(samples),*samples))
    return mem.getvalue()

def main():
    check = '--check' in sys.argv
    ROOT.mkdir(parents=True,exist_ok=True)
    total=0
    for stem,n,base in [('wood',4,83471),('film',3,96031)]:
        for i in range(n):
            dst=ROOT/('%s_%d.wav'%(stem,i)); blob=render(base+i*597,stem=='film')
            if check:
                if dst.read_bytes()!=blob: raise SystemExit("diff: "+str(dst))
            else: dst.write_bytes(blob)
            total+=len(blob)
    print(f'Deck Foley: 7 deterministic mono PCM voices, {total} bytes')
if __name__=='__main__': main()
