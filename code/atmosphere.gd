extends Node3D

const WeatherSky=preload("res://shaders/sky.gdshader")
const SKY_PATHS=[
 "res://art/kloppenheim_06_puresky.hdr",
 "res://art/kloofendal_48d_partly_cloudy_puresky.hdr",
 "res://art/industrial_sunset_puresky.hdr",
 "res://art/kloppenheim_06_puresky.hdr"]
const SOURCE_AZIMUTH=[.702563,.596719,.635068,.702563]
const WARMTH=[Vector3(1.0,.746,.482), Vector3(1.0,.946,.849), Vector3(1.0,.61,.289), Vector3(.52,.711,1.)]
const SOLAR_ANGLE=[.103,.836,.087,.185]
const HEIGHT=[.08130,.836,.07056,.185]
const AZIMUTH=[.383,-.37,.357,.425]
const SKY_ENERGY=[.485,1.62,.541,.176]
# More suspended spray under a low sun; the storm widens the horizon band.
const SEA_HAZE=[.36,.12,.48,.15]
const CLOUDS=preload("res://art/squall.hdr")
var last_squall_frame=-1
var last_sky_frame=-1
var night_mode:=false
var catalog:Texture2D
var last_flash=-1.
var last_squall_azimuth=0.
const SEA_BOUNCE_AIM = Vector3(-.401,.318,-.21)
const SEA_BOUNCE_COLOR = Color("a8d8f8")
const FLASH_COLOR = Color("d6e4ff")
var env=Environment.new()
var sky_material=ShaderMaterial.new()
var sun=DirectionalLight3D.new()
var sea_mat:ShaderMaterial
var data:Texture2D
var time_id=-1
var previous_weather=-1.
var current_storm=0.
var world=WorldEnvironment.new()
var skybox=Sky.new()
var moon_sky:Sky
var direction=Vector3.UP
var fill=DirectionalLight3D.new()
func _ready():
 skybox.sky_material=sky_material
 sky_material.shader=WeatherSky
 sky_material.set_shader_parameter("lunar_atlas",preload("res://art/lroc_color_poles_1k.jpg"))
 skybox.radiance_size=Sky.RADIANCE_SIZE_256
 skybox.process_mode=Sky.PROCESS_MODE_INCREMENTAL
 env.sky=skybox
 env.background_mode=Environment.BG_SKY
 env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
 env.ambient_light_sky_contribution=.88
 env.ambient_light_color=Color("a4b5c8")
 env.ambient_light_energy=.577
 env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
 env.tonemap_mode=Environment.TONE_MAPPER_ACES
 env.tonemap_exposure=.98
 env.tonemap_white=5.0
 env.glow_enabled=true
 env.glow_intensity=.19
 env.glow_bloom=0.
 env.glow_strength=.70
 env.glow_hdr_threshold=2.15
 env.glow_hdr_scale=.82
 env.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
 env.ssao_enabled=true
 env.ssao_radius=.642
 env.ssao_intensity=2.47
 env.ssao_power=1.37
 env.ssao_detail=1.16
 env.ssao_light_affect=.29
 env.adjustment_enabled=true
 env.adjustment_saturation=1.025
 env.adjustment_contrast=1.015
 env.adjustment_brightness=1.
 world.environment=env
 add_child(world)
 sun.shadow_enabled=true
 sun.directional_shadow_max_distance=125.
 sun.directional_shadow_fade_start=.923
 sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
 sun.directional_shadow_split_1=.118
 sun.directional_shadow_split_2=.328
 sun.directional_shadow_split_3=.597
 sun.shadow_bias=.014
 sun.shadow_normal_bias=.718
 sun.shadow_blur=.813
 sun.light_angular_distance=.53
 sun.light_cull_mask=7
 sun.name="Sun"
 add_child(sun)
 fill.light_cull_mask=5
 fill.shadow_enabled=false
 fill.light_color=SEA_BOUNCE_COLOR
 fill.light_energy=.383
 fill.name="Sea bounce"
 add_child(fill)
 fill.look_at(fill.global_position + SEA_BOUNCE_AIM)
# A Sky owns its filtered reflection/irradiance map. Reusing the daylight
# map on a hard cut to moonlight leaves the ship sunlit while several
# roughness layers are still being filtered. Keep the two domains apart;
# each shader can still update its own clouds incrementally while sailing.
func select_sky_domain(is_night:bool) -> void:
 if is_night and moon_sky==null:
  var moon_material:=ShaderMaterial.new()
  moon_material.shader=WeatherSky
  moon_material.set_shader_parameter("lunar_atlas",preload("res://art/lroc_color_poles_1k.jpg"))
  moon_sky=Sky.new()
  moon_sky.radiance_size=Sky.RADIANCE_SIZE_128
  moon_sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL
  moon_sky.sky_material=moon_material
 var next_sky:Sky = moon_sky if is_night else skybox
 if env.sky==next_sky:
  return
 env.sky=next_sky
 sky_material=next_sky.sky_material
 # Rebind the current clock/flash when returning to a dormant material,
 # even if the captain cycled modes with the simulation paused.
 last_sky_frame=-1
 last_squall_frame=-1
 last_flash=-1.
func setup(id:int,weather:float,water:ShaderMaterial):
 sea_mat=water
 if time_id!=id:
  time_id=id
  night_mode=id==3
  select_sky_domain(night_mode)
  if night_mode and catalog==null:
   catalog=load("res://art/starmap_2020_4k.exr")
  if night_mode: sky_material.set_shader_parameter("stars",catalog)
  # Night uses its own softly illuminated atmosphere and natural moon colour.
  # Never leave the daylight grading active after switching into night.
  env.glow_intensity=.398 if night_mode else .19
  env.glow_bloom=.022 if night_mode else 0.
  env.glow_hdr_threshold=1.38 if night_mode else 2.15
  env.adjustment_saturation=1.014 if night_mode else 1.025
  env.ambient_light_sky_contribution=.973 if night_mode else .88
  data=load(SKY_PATHS[id])
  var az:float=AZIMUTH[id]
  var e:float=SOLAR_ANGLE[id]
  direction=Vector3(sin(az)*cos(e),sin(e),-cos(az)*cos(e)).normalized()
  # Cast real shadows from the same azimuth and elevation as the HDR sun
  # and ocean glint, even at golden hour. Local -Z is light travel.
  sun.look_at(sun.global_position-direction,Vector3.UP)
  for mat in [sky_material,sea_mat]:
   mat.set_shader_parameter("panorama",data)
   mat.set_shader_parameter("squall_clouds",CLOUDS)
   mat.set_shader_parameter("evening",float(id==2))
   mat.set_shader_parameter("night",float(night_mode))
   mat.set_shader_parameter("rotation_y",SOURCE_AZIMUTH[id]-az)
   mat.set_shader_parameter("elevation_bias",e-HEIGHT[id])
   mat.set_shader_parameter("to_sun",direction)
   mat.set_shader_parameter("sun_color",WARMTH[id])
   mat.set_shader_parameter("power_sky",SKY_ENERGY[id])
   mat.set_shader_parameter("haze",SEA_HAZE[id])
  previous_weather=-1.
 if absf(weather-previous_weather)>.013:
  previous_weather=weather
  sky_material.set_shader_parameter("storm",weather)
  sea_mat.set_shader_parameter("storm",weather)
  var clear_sun:=1.-smoothstep(.05,.97,weather)
  sun.light_energy=lerpf(.079 if night_mode else .24,[2.847,3.106,2.394,.291][id],clear_sun)
  sun.light_color=Color.from_string(["ffe0b1","fff7e7","ffcf98","adcfff"][id],Color.WHITE).lerp(Color("b5d2f2"),weather)
  env.ambient_light_energy=lerpf(.48,.389,weather) if night_mode else lerpf(.645,.81,weather)
  fill.light_energy=bounce_energy(weather)+maxf(0.,last_flash)*2.73
  env.tonemap_exposure=lerpf([.98,.93,1.0,1.24][id],1.47 if night_mode else 1.07,weather)
func bounce_energy(coverage:float) -> float:
 return lerpf(.037,.018,coverage) if night_mode else lerpf(.29,.12,coverage)

func quality(level:int):
 env.ssao_enabled=level>=1
 env.glow_enabled=level>=1
 sun.shadow_enabled=true
 sun.directional_shadow_max_distance=140 if level==2 else 110
 RenderingServer.directional_shadow_atlas_set_size([2048,4096,4096][level],true)


# The visible sky and reflected water share one time, storm coverage and flash.
# A 20 Hz cloud clock moves the 4K panorama by <0.07 texel between updates;
# avoid dirtying the environment's incremental radiance map on every physics tick.
func storm_light(t:float,cover:float,flash:float,az:float):
 if sea_mat==null:
  return
 var coverage=clampf(cover,0.,1.)
 var lightning=maxf(0.,flash)*coverage if coverage>.001 else 0.
 # The real star chart and drifting clear cloud panorama share the clock.
 # At complete squall the hidden clear sky need not invalidate the sky probe.
 var sky_frame=int(floor(t*10.))
 if coverage<.999 and sky_frame!=last_sky_frame:
  last_sky_frame=sky_frame
  for mat in [sky_material,sea_mat]:
   mat.set_shader_parameter("sky_clock",float(sky_frame)/10.)
 var cloud_frame=int(floor(t*20.))
 var cloud_tick=coverage>.001 and cloud_frame!=last_squall_frame
 var flash_changed=not is_equal_approx(last_flash,lightning)
 var azimuth_changed=lightning>.001 and not is_equal_approx(last_squall_azimuth,az)
 if cloud_tick or flash_changed or azimuth_changed:
  for mat in [sky_material,sea_mat]:
   if cloud_tick:
    mat.set_shader_parameter("squall_time",float(cloud_frame)/20.)
   if flash_changed:
    mat.set_shader_parameter("squall_flash",lightning)
   if flash_changed or azimuth_changed:
    mat.set_shader_parameter("squall_azimuth",az)
  if cloud_tick:
   last_squall_frame=cloud_frame
  # Use the same source direction as the luminous patch, so sheet lightning
  # actually changes which side of the sails and fittings catches the light.
  # Reuse the existing unshadowed fill: no extra light or shadow pass.
  if flash_changed or azimuth_changed:
   var source:=Vector3(.974*sin(az),.225,-.974*cos(az)).normalized()
   var w:=smoothstep(0.,.25,lightning)
   var aim:=SEA_BOUNCE_AIM.normalized().slerp(-source,w)
   fill.look_at(fill.global_position+aim,Vector3.UP)
   fill.light_color=SEA_BOUNCE_COLOR.lerp(FLASH_COLOR,w)
  last_flash=lightning
  last_squall_azimuth=az
 # Preserve Kraken's weather-adaptive sea bounce; lightning adds to it.
 fill.light_energy=bounce_energy(coverage)+lightning*2.73
