# Marine mixed-layer optics

This module is a dependency for the experimental marine branch. It intentionally does not replace the active water shader or require a new node in the main scene.

## Integrating with the Ultimate ocean

1. After `atmosphere.gdshaderinc` and **before** the fish include:

   ```glsl
   #include "res://shaders/ultimate_water_optics.gdshaderinc"
   varying float marine_load;
   ```

2. In `vertex()`, after computing `froth` and before `wpos=position;`:

   ```glsl
   float mixing = max(storm, 0.65 * smoothstep(0.274, 2.34, intensity.x));
   marine_load = aurora_suspended_matter(position.xz, mixing, max(froth.x, 0.35*froth.y));
   ```

   `position` is the displaced world position in metres; `storm` is the existing 0–1 atmospheric coverage; `intensity.x` is the actual interpolated sea amplitude. Calm and normal breeze have different mixing even when both skies are clear. The existing froth envelope supplies local entrained air. No shader clock or new texture is required.

3. In `fragment()`, after the storm multiplier on `ocean` and **before** the reflected-sky / trough terms:

   ```glsl
   ocean = aurora_water_body(ocean, NoV, NoL, to_sun.y, storm, marine_load, medium);
   ```

4. If the optional fish module is present, use its six-argument hook immediately before `vec3 color=mix(ocean,env,fresnel)`:

   ```glsl
   ocean = marine_transmission_parcel(ocean,wpos,N,eye,storm,marine_load);
   ```

   Its atlas supplies local pigment, coverage and actual refracted exit length. The optical routine `aurora_submerged_contrast(depth_m,exit_m,sun_y,storminess,particles)` returns **RGB linear contrast transfer**, not final radiance or alpha. It models depth-dependent incident illumination and a separate Beer–Lambert return path. The main water shader already applies sky Fresnel, mirror, wave shadow, glitter, foam and aerial perspective; **do not reapply them in the fish transfer**. Fish in a surface foam pit may be visible, while a white film or a grazing reflection hides the school. The helper choice does not affect fish AI or population.

## What it is, and is not

A calm, high sun lights the near volume, with broad world-space changes in particulate loading. A low sun reduces downwelling light. Waves and the ship's residual aeration mix a thicker, less transparent layer; under a squall the source loses its direct component. The finite refracted path avoids a black grazing band. The old deep-water and crest material still supplies the radiance below the layer. The existing `medium` envelope fades the extra body shading to precisely zero at distance. No transparency sorting, scene/depth readback, floor, caustic projection or new reflection pass. Constants are broad-band art-direction parameters, **not calibrated measurements** of a particular ocean. This models surface views; it is not an underwater camera.

**Costs:** one interpolator, three slow spatial waves per water vertex, one three-channel transmission per near water pixel. A fish adds only its own atlas/exit calculation and, for covered fish texels, three-channel transport. No hardware frame-time benchmark is claimed.

## Verification

- Run `godot --path . --rendering-method forward_plus --audio-driver Dummy --script res://tools/qa/marine_optics_gpu.gd -- --qa` from a graphical session. The test executes the real include and reads a 120×12 GPU target. It exits nonzero for failures or missing readback; dummy/headless rendering is not meaningful for this test.
- Set `AURORA_OPTICS_OUTPUT` to an existing directory and run the same command with `--resolution 960x540 --fixed-fps 60 --script res://tools/qa/marine_optics_ab.gd` in place of the test script. Run on the **unhooked** ocean baseline with the include available. The harness patches only the in-memory shader, toggles one test uniform, and asserts each before/after pair preserves the exact simulation time and camera transform. It refuses an already-integrated or ambiguous baseline.
- The two scenarios use the actual bow station, legal outboard camera angles, native water/materials, weather and the same azimuth. There are no fake test fish or bottom textures; the independent fish branch verifies the fish atlas.
