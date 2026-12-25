# Marine mixed-layer optics

This module is a dependency for the experimental marine branch. It intentionally does not replace the active water shader or require a new node in the main scene.

## Latest ocean: moonlight, compute wake and floating origin

For the reconciled night-capable ocean descended from main `2053acd`, use the include and `varying float marine_load;` shown below, with these **current** calls:

```glsl
// End of vertex(), after froth and compute 'wash' are both populated:
float mixing = max(storm,0.65*smoothstep(0.274,2.34,intensity.x));
marine_load = aurora_suspended_matter_rebased(position.xz,detail_origin,mixing,
    max(wash.w,max(froth.x,0.35*froth.y)));

// In fragment(), AFTER both the storm and night multipliers on ocean,
// BEFORE reflected sky/trough sampling, i.e. before the dielectric interface:
ocean = aurora_water_body_lit(ocean,NoV,NoL,to_sun.y,storm,marine_load,medium,night);

// When the fish include is present, immediately BEFORE mix(ocean,env,fresnel):
ocean = marine_transmission_conditions(ocean,wpos,N,eye,storm,marine_load,night);
```

`detail_origin` is the reconciled ocean's cumulative positive domain shift in metres per axis modulo 10,000 (NOT an FFT offset). The new phase field tiles with integer harmonics across that wrap, so parcel clarity does not step on a rebase. For raw main without that uniform, declare a vec2 and set it on domain shift to the cumulative shift modulo 10,000 in each axis; do not use `shift_a`, which wraps at 208 m. Incoming submerged radiance is already night-graded. The lit helper attenuates **only the new scattered light**, and the fish's `AURORA_WATER_OPTICS_LIT` path calls `aurora_submerged_contrast_lit(depth,exit_length,to_sun.y,storm,particles,night)` instead of separately dimming the atlas a second time. Directional moon, existing lantern water reflections and surface glints remain untouched. This is not bioluminescence.

## Day-only Ultimate ocean (also reproduces the reference captures)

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

- Run `godot --path . --rendering-method forward_plus --audio-driver Dummy --script res://tools/qa/marine_optics_gpu.gd -- --qa` from a graphical session. The test executes the real include and reads a 170×12 GPU target. It exits nonzero for failures or missing readback; dummy/headless rendering is not meaningful for this test.
- Set `AURORA_OPTICS_OUTPUT` to an existing directory and run the same command with `--resolution 960x540 --fixed-fps 60 --script res://tools/qa/marine_optics_ab.gd` in place of the test script. Run on the **unhooked** ocean baseline with the include available. The harness patches only the in-memory shader, toggles one test uniform, and asserts each before/after pair preserves the exact simulation time and camera transform. It refuses an already-integrated or ambiguous baseline.
- The two scenarios use the actual bow station, legal outboard camera angles, native water/materials, weather and the same camera input bearing. There are no fake test fish or bottom textures; the independent fish branch verifies the fish atlas.

### Recorded GPU and scene checks

Godot 4.7.2.stable.official.ed1daf0bf, Vulkan 1.4 / Forward+ on Mesa llvmpipe. The latest 17 GPU checks pass, including metre-space continuity under a 1,000 m shift and a 10,000 m wrap, low-light pigment, and absence of an added daylight scattering source at night. The compiled daytime compatibility entry points exactly match the day path. No hardware GPU performance result is implied.

Four matched actual game captures were taken on ocean `a234fad` and atmosphere `429231c`, using the unchanged day APIs. High quality, native 960×540. The calm pair at sea 0.274/cloud 0.0 changed 58.445% of pixels by more than two 8-bit levels in at least one channel; the squall pair at sea 2.34/cloud 1.0 changed 35.549%. Mean absolute RGB difference: 3.342 and 3.497 levels respectively. Top tenth of the image measured exactly zero difference in both pairs. These are small body-lighting corrections, not a whole-image grade. Night-capable unhooked versions can also run the A/B harness to record an additional moonlit pair.
