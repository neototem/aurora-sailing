# Working the sheet by ear

At the tail of the starboard main tackle, take the line with **E**. **J** draws it in with a rough fibre rub; **K** lets it slip out with a lighter, finer rasp. On the pad use **B+A** to take/release and **B+↑/↓** to work. Belaying, holding a key at the hard stop and looking at a swinging boom do not make running-line noise.

This is an angular-equivalent *sheet-setting* contact, not a claimed simulation of rope length or measured line tension. The observer follows the solver's accepted `sheet_limit` change; it never writes navigation or control state. A small start threshold rejects jitter but responds to a deliberate short tug. Continued setting travel retriggers texture by distance; a per-direction refractory period prevents chatter. The assisted-to-manual pickup and restore/seek jumps do not count. Level follows cloth fill and hoist. The 3D point is the installed main tackle's actual winch/tail endpoint. Both one-shot sources live under the ship-following soundscape, are singly voiced, and use its existing game-specific limiter. No contact voice or WAV is allocated until actual travel. The fresh-ship gate wakes the cheap observer when the sheet is first gripped, even if the player has never touched the pump or mat.

## Assets and test

`python3 tools/foley/deckwork_sheet.py` deterministically regenerates both original 24 kHz, 16-bit mono one-shots (18,040 bytes total on disk). They are band-limited noise shaped by irregular material contacts; no recording, instrument, music, loop or paid resource was used. WAV imports retain uncompressed PCM.

Using Godot 4.7.2 stable official on Linux:

    godot --headless --import
    python3 tools/qa/native_build.py check
    godot --headless --audio-driver Dummy --max-fps 120 --script res://tools/qa/deckwork_sheet_foley.gd

72 focused checks in the running scene, including fresh grip, real routed keyboard/pad, quick reversal near the stop, positions through hull movement, reach, mute, chart, pilot, pause, camera switch, rebase and F5/F9. A matched 0.8-second payout made 4 contacts at each of 30/60/120 Hz. In one software capture after the game's limiter, idle/belayed PCM was exactly zero; peak/RMS for easing were 0.122/0.020 and for hauling 0.158/0.016. Existing pump/mat audio (25), walking audio (27), and working-sheet (43) checks passed separately. No hardware speaker, production ambience balance, platform performance, or native Mac/Windows playback result is implied.
