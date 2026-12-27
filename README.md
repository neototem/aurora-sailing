# Aurora · Open Sea

> **Experimental project** — built with minimal prompts.

A native Windows x64 sailing prototype built on **Godot 4.7.2** (`Forward+`, **Vulkan**). A single two-masted gaff schooner, open ocean with no islands, and free sailing — already under sail from the start.

## Quick Start

1. Extract the ZIP completely into a separate folder.
2. Run **`Aurora.exe`** (keep **`Aurora.pck`** in the same directory).
3. No browser, internet connection, or Godot editor is required.

**Requirements:** Vulkan-capable GPU with an up-to-date driver. Expect a longer first launch while shaders compile.

## First Sail

- **Wildlife:** Watch the water near the bow. When bottlenose dolphins appear, press **`F`** for a close-up view, **`G`** to cycle nearby animals, and **`F`** to return. Press **`H`** to hide the HUD.
- **Autopilot:** Press **`Tab`** to open the chart, left-click on the water, press **`P`**, and close the chart. The schooner will tack against headwinds toward the waypoint. The chart shows your track, forecast, currents, and wildlife zones while the ship keeps moving.
- **Pause:** Close the chart and press **`Esc`** to stop time.

## Controls

### Keyboard & Mouse

| Input | Action |
| --- | --- |
| `A` / `D` or `←` / `→` | Turn port or starboard |
| `W` / `S` or `↑` / `↓` | Hoist or furl sails |
| `V`, `J` / `K` | Auto or manual sheets; adjust tension |
| `P` | Hold heading or sail to waypoint (`A`/`D` restores manual control) |
| `E` | Go to deck; operate helm, pump, and emergency patch |
| `WASD` + Mouse | Walk the deck and look around |
| `F`, `G` | Observe wildlife; cycle to next animal |
| `Tab` | Open or close chart |
| Left / Right click (chart) | Place or remove waypoint |
| Drag, Wheel, `Space`, `L` | Pan chart, zoom, center on ship, switch layer |
| Drag mouse | Look around |
| Mouse wheel | Zoom |
| `C` | Cycle camera (exterior, waves/bow, helm) |
| `R` | Reset initial camera angle |
| `1` / `2` / `3` | Light breeze, fresh breeze, storm |
| `4` / `5` | Automatic weather or fog |
| `T` / `Y` | Dawn, day, dusk, night, or resume sun motion |
| `Q` | Cycle graphics profile |
| `H` / `M` | Hide HUD or mute audio |
| `F5` / `F9` | Save voyage (keeps one backup) or load save from sea/chart |
| `F11` / `Esc` | Fullscreen or pause menu |

### Sailing & Damage Notes

- Headwinds reduce speed; beam reaches with raised sails build it fastest. Reduce sail area in storms to limit heel.
- Heading, route, log, damage, weather, and wave phase are saved/restored locally (returning you astern; deck actions reset and wildlife/splash encounters restart).
- Account for current drift. Hull breaches and bilge water affect speed and handling — use the pump and patch, or use the pause menu repair option for practice.

### Gamepad

- **Movement & View:** Left stick (steer), right stick (look), `RT`/`LT` (sails), `LB`/`RB` (zoom), `R3` (reset view).
- **Modes & HUD:** `Y` (camera), `X` (hide HUD), `Start` (menu), `A` (confirm), `B` (back/resume).
- **Combos:** `B + X` (wildlife view), `B + Y` (cycle views), `B + A` (step onto deck).
- **Chart (`Back`):** `A` (place waypoint), `X` (delete), `Y` (autopilot), `B` (close).
- **Environment (D-pad):** Left/Down/Right (weather), Up (lighting).

## Performance

Press **`Q`** to cycle three graphics profiles. For lower-overhead runs, use **`Aurora - Economy.cmd`** from the archive or launch with:

```sh
Aurora.exe -- --economy
