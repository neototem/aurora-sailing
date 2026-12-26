# First-person on a moving deck

`E` leaves the wheel; use WASD or the left stick to walk. Captured mouse and the right stick look immediately on the next drawn frame. Releasing capture stops walking. Approaching the fitted wheel and pressing E again preserves the actual eye position.

The walker computes the slope of the finished planks (sheer and crown), then transforms it through the actual moving hull's orientation into gravity space. Walking uphill, downhill or across a heel shortens the stride without sliding an idle sailor sideways; stepping backwards or sideways is slower than walking ahead. Spar ducking and the existing body/rail grid remain authoritative.

Each accepted step produces at most 12 mm of downward eye travel, not a time-based bob, side sway, camera roll or FOV effect. The existing level-horizon option (middle click / gamepad A) also eases that step motion away. Board/stop, pause and a blocked rail cannot generate footfalls. No new geometry, draws, textures, audio dependency or allocation per step. The new optional read-only Foley contract is `camera.walker.step_serial` (odd/even contacts, no reset on board) and `last_step_speed` (metres per second at previous footfall). Initialize observers with the current counter when switching views.

Run the shipped scene's existing `tools/qa/deck_watch.gd` and new `tools/qa/immersion_deck.gd`:

```sh
godot --headless --audio-driver Dummy --path . --script res://tools/qa/immersion_deck.gd -- --qa
```

These tests check true shipped colliders, input, contact distance, slope response, comfort and transitions. Headless checks do not validate real mouse capture, GPU rendering, frame rate or human comfort.
