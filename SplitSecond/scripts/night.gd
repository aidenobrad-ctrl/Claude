class_name Night
## Environments: each place at night, and the garage's studio.


static func outside(place: int) -> WorldEnvironment:
	var look := Places.get_place(place)
	var e := _base()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sm.set_shader_parameter("place", place)
	e.sky = Sky.new()
	e.sky.sky_material = sm
	e.sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = look["ambient"]
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	e.fog_density = look["fog"]
	e.fog_light_color = look["fog_col"]
	e.fog_light_energy = 1.0
	e.fog_sky_affect = 0.0
	var w := WorldEnvironment.new()
	w.environment = e
	return w


static func studio() -> WorldEnvironment:
	var e := _base()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/studio_sky.gdshader")
	e.sky = Sky.new()
	e.sky.sky_material = sm
	e.sky.radiance_size = Sky.RADIANCE_SIZE_256
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.014, 0.019)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.45
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var w := WorldEnvironment.new()
	w.environment = e
	return w


static func _base() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.12
	e.tonemap_white = 1.8
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# The OpenGL fallback for phones without Vulkan crushes these dark scenes.
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		e.tonemap_exposure = 3.0
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_strength = 0.95
	e.glow_bloom = 0.02
	e.glow_hdr_threshold = 0.95
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	return e
