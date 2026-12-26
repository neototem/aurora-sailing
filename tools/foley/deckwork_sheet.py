"""Generate short original, unpitched sheet contact effects; no recordings used."""
import math
from pathlib import Path
import random
import struct
import wave

RATE = 24000
OUT = Path(__file__).resolve().parents[2] / "art/audio/deckwork_sheet"


def make(name, seed, duration, easing):
    rng = random.Random(seed)
    # Repeatable, irregular stick/slip contact. A taut running fall has
    # finer fast fibres; drawing it in works a slower bundle against the lead.
    events, t = [], .006
    while t < duration - .018:
        events.append((t, rng.uniform(.002, .009), rng.uniform(.18, .64)))
        t += rng.uniform(.006, .013) if easing else rng.uniform(.014, .027)
    fast = slow = wood = 0.
    samples = []
    for i in range(round(RATE * duration)):
        t = i / RATE
        n = rng.uniform(-1, 1)
        fast += (.52 if easing else .27) * (n - fast)
        slow += (.091 if easing else .050) * (fast - slow)
        wood += .038 * (slow - wood)
        envelope = min(1., t / .014, (duration - t) / .036)
        grain = sum(a * math.exp(-(t - start) / tau)
                    for start, tau, a in events if 0. <= t - start < .048)
        # Short dissipative material contacts, not a musical pitch/loop.
        scrape = (fast - slow) * (.18 + grain) + (slow - wood) * (1.58 * grain + .32)
        samples.append(scrape * envelope * envelope)
    scale = 21700 / max(map(abs, samples))
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / (name + ".wav")), "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        f.writeframes(struct.pack("<%dh" % len(samples), *[round(x * scale) for x in samples]))


if __name__ == "__main__":
    make("deckwork_haul", 80913, .180, False)
    make("deckwork_ease", 71561, .194, True)
