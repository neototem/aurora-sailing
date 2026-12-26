# Open water: navigation, horizon, and colour

Aurora already had no finite navigational border. The water mesh follows the
schooner; the game shifts the origin in 1 km increments when a local axis
exceeds 768 m. The integer voyage offset is not a map boundary or a distance
sailed odometer. There are no islands, terrain chunks or stored sea tiles.

## What changes

* The mesh now spans **160 km across** (previously 5.328 km); the public
  camera clips at 80 km instead of 3.4 km. This is coverage, not an 80 km
  visible horizon at deck height. Only the outer 16% of each grid axis is
  stretched. All three quality tiers retain their exact vertex/index counts,
  the near water lattice, the Sargassum interpolation and the 243 m ship
  reflection camera. Quality high remains 352,800 triangles in one surface.
* The distant surface follows the tangent-plane approximation
  `y = -(x² + z²) / (2R)`, with mean Earth radius `R = 6,371,000 m`.
  The bend is calculated once per mesh, not per frame. It is disabled inside
  256 m and fully applied at 512 m. The geometric horizon is about 7.1 km
  from a 4 m eye and 39.9 km from a 125 m eye; haze may hide it earlier.
  This models neither refraction nor globe-circumnavigating navigation.
  Wave displacement fades where the lattice no longer resolves the crests.
* Regional water masses gradually shift the **water body** toward clear blue
  or slightly greener, more particulate water. Three crossing 22–33 km
  wavelengths are evaluated in world metres, independently of the FFT tiles
  and the 10 km foam wrapper. The CPU passes a local value and gradient; no
  extra texture, scene, terrain or draw pass is allocated. Reflection, lamp
  and foam colours are not tinted. This is art-directed offshore variation,
  not sampled oceanographic data.
* FFT texture offsets are reduced modulo each independent period in scalar
  double precision **before** conversion to the GPU's small float vectors.
  On a 1,024 km eastward test the previous capillary address drifted
  19.315 mm; the new maximum error against the scalar reference was
  0.000237 mm. The simulation, near geometry and physical wake tank stay local.

## Reproduce

From the project root with the matching Godot 4.7.2 editor and imported assets:

```sh
godot --headless --path . --audio-driver Dummy --script res://tools/qa/integration/ocean_expanse.gd -- --qa
godot --path . --audio-driver Dummy --resolution 960x540 --fixed-fps 60 --script res://tools/qa/integration/ocean_horizon_gpu.gd -- --qa
```

The first test advances positions along a 2,560 km rectangular route and
calls the actual scene's rebase transaction 2,560 times. It is not a
real-time 2,560 km playthrough. It checks local hull/wave elevations,
FFT phases, visible wake addresses, shoal/plant anchoring, geographic
water colour, all three mesh budgets and sampled geometric horizon angles.
The second runs on a graphical device, colours the real water mesh for
coverage, and compares the rendered horizon against camera rays at 4, 125
and 320 m. It tests geometry rather than making a material beauty claim.
This is a local tangent sea with a signed 32-bit metre-per-axis voyage log;
it is not a claim of infinite numerical range or persistence across restarts.

References: [Godot large-world coordinates](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html);
[Godot depth precision](https://godotengine.org/article/introducing-reverse-z/);
[NASA mean Earth radius](https://science.nasa.gov/wp-content/uploads/2023/09/Stanford_Space_Weather_Monitoring_for_Teachers.pdf);
[NOAA: why the ocean appears blue or green](https://oceanservice.noaa.gov/facts/oceanblue.html).
