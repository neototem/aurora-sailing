extends Node3D

const WeatherSky=preload("res://shaders/sky.gdshader")
const SKY_PATHS=[
 "res://art/kloppenheim_06_puresky.hdr",
 "res://art/kloofendal_48d_partly_cloudy_puresky.hdr",
 "res://art/industrial_sunset_puresky.hdr"]
const SOURCE_AZIMUTH=[.702563,.596719,.635068]
const WARMTH=[Vector3(1.0,.746,.482), Vector3(1.0,.946,.849), Vector3(1.0,.61,.289)]
const SOLAR_ANGLE=[.103,.836,.087]
const HEIGHT=[.08130,.836,.07056]
const AZIMUTH=[.383,-.37,.357]
const SKY_ENERGY=[.245,.828,.252]
const CLOUDS=preload("res://art/squall.hdr")
var last_flash=-1.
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
var direction=Vector3.UP
var fill=DirectionalLight3D.new()
func _ready():
 skybox.sky_material=sky_material
 sky_material.shader=WeatherSky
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
 env.tonemap_exposure=1.04
 env.tonemap_white=5.0
 env.glow_enabled=true
 env.glow_intensity=.292
 env.glow_bloom=.022
 env.glow_strength=.915
 env.glow_hdr_threshold=1.38
 env.glow_hdr_scale=1.1
 env.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
 env.ssao_enabled=true
 env.ssao_radius=.642
 env.ssao_intensity=2.47
 env.ssao_power=1.37
 env.ssao_detail=1.16
 env.ssao_light_affect=.29
 env.adjustment_enabled=true
 env.adjustment_saturation=1.109
 env.adjustment_contrast=1.043
 env.adjustment_brightness=1.003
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
 sun.light_angular_distance=.31
 sun.light_cull_mask=3
 sun.name="Sun"
 add_child(sun)
 fill.light_cull_mask=1
 fill.shadow_enabled=false
 fill.light_specular=0.
 fill.light_color=Color("a8d8f8")
 fill.light_energy=.267
 fill.name="Sea bounce"
 add_child(fill)
 fill.look_at(Vector3(-.401,.318,-.21))
func setup(id:int,weather:float,water:ShaderMaterial):
 sea_mat=water
 if time_id!=id:
  time_id=id
  data=load(SKY_PATHS[id])
  var az:float=AZIMUTH[id]
  var e:float=SOLAR_ANGLE[id]
  direction=Vector3(sin(az)*cos(e),sin(e),-cos(az)*cos(e)).normalized()
  var incoming=direction
  incoming.y=maxf(.212,direction.y)
  sun.look_at(-incoming)
  for mat in [sky_material,sea_mat]:
   mat.set_shader_parameter("panorama",data)
   mat.set_shader_parameter("squall_clouds",CLOUDS)
   mat.set_shader_parameter("evening",float(id==2))
   mat.set_shader_parameter("rotation_y",SOURCE_AZIMUTH[id]-az)
   mat.set_shader_parameter("elevation_bias",e-HEIGHT[id])
   mat.set_shader_parameter("to_sun",direction)
   mat.set_shader_parameter("sun_color",WARMTH[id])
   mat.set_shader_parameter("power_sky",SKY_ENERGY[id])
  previous_weather=-1.
 if absf(weather-previous_weather)>.013:
  previous_weather=weather
  sky_material.set_shader_parameter("storm",weather)
  sea_mat.set_shader_parameter("storm",weather)
  sun.light_energy=lerpf([2.847,3.106,2.394][id],.326,weather)
  sun.light_color=Color.from_string(["ffe0b1","fff7e7","ffcf98"][id],Color.WHITE).lerp(Color("b5d2f2"),weather)
  env.ambient_light_energy=lerpf(.735,.843,weather)
  env.tonemap_exposure=lerpf([1.04,.966,1.02][id],1.2,weather)
func quality(level:int):
 env.ssao_enabled=level>=1
 env.glow_enabled=level>=1
 sun.shadow_enabled=true
 sun.directional_shadow_max_distance=140 if level==2 else 110
 RenderingServer.directional_shadow_atlas_set_size([2048,4096,4096][level],true)

func storm_light(t:float,cover:float,flash:float,az:float):
 var lightning=flash*cover
 if cover>.001:
  for mat in [sky_material,sea_mat]:
   mat.set_shader_parameter("squall_time",t)
   mat.set_shader_parameter("squall_flash",lightning)
   mat.set_shader_parameter("squall_azimuth",az)
 if last_flash!=lightning:
  fill.light_energy=.267+lightning*2.73
  last_flash=lightning
