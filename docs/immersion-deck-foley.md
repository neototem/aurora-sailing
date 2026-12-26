# Walking the deck: boot contact Foley

Walking in first person now strikes the actual deck. Hull roll, the wake, mouse
look, and pushing a blocked direction do not count as walking. A confirmed plant
comes from the embodied walker's monotonically increasing step serial and contact
speed when present. The compatible Foundation walker uses accepted ship-relative
path length instead. A change of camera, boarding, warp, pause or mute cannot
queue a burst of old steps. Fixed helm/bow and chase views remain silent.

Each footprint is positioned at plank height under the shoe. Heel and toe impacts
excite short, noisy timber resonances. Four dry variants, small bounded pitch
variation and non-repetition prevent a repeating pattern. The same CPU port and
starboard runout fronts used by the deck shader distinguish a dry board, a damp
mark (a softer strike) and an actual free water film (a short extra swish). A rain
or storm preset alone never plays the saltwater effect. This is not a depth or
fluid simulator.

The seven mono 24 kHz PCM effects are original, generated offline with Python
standard library only, under 63 kB of source WAVs combined. No downloaded samples,
music, network, per-frame acoustic synthesis, or continually running extra voices.
Two alternating shoes and one optional film voice are allocated only on the first
contact. The game bus, volume, mute and pause behavior remain shared with the rest
of the ship's sound.

Run from the project root after importing with the matching official Godot editor:

    python3 tools/foley/deck_contacts.py --check
    godot --headless --audio-driver Dummy --script res://tools/qa/immersion_deck_foley.gd
    godot --headless --audio-driver Dummy --script res://tools/qa/soundscape_smoke.gd
    godot --headless --audio-driver Dummy --script res://tools/qa/deck_watch.gd

The first fixture captures the real mixer after the game bus limiter; only the
pre-existing ambient voices are diverted to a muted QA bus so silence and impact
levels are measurable in isolation. Sample counts/peaks are expected to vary by
mix boundary and shoe variant. This is not a Mac speaker/headphone listening test.
