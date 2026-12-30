class_name Effects
extends Node3D
## Sparks, tyre smoke, spray and debris.

var sparks: GPUParticles3D
var smoke: Array[GPUParticles3D] = []
var spray: GPUParticles3D
var chips: GPUParticles3D
var sparks_t := 0.0


func _ready() -> void:
	var puff: Texture2D = load("res://assets/tex/puff.png")
	sparks = _emitter(110, 0.5, _spark_mesh())
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.12, -1)
	pm.spread = 16.0
	pm.gravity = Vector3(0, -14, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	pm.particle_flag_align_y = true
	pm.color_ramp = _ramp([Color(1.0, 0.95, 0.8, 1), Color(1.0, 0.55, 0.12, 1), Color(0.8, 0.15, 0.02, 0)])
	sparks.process_material = pm
	sparks.explosiveness = 0.25

	chips = _emitter(34, 1.5, _chip_mesh())
	var cm := ParticleProcessMaterial.new()
	cm.spread = 24.0
	cm.gravity = Vector3(0, -9.8, 0)
	cm.scale_min = 0.4
	cm.scale_max = 1.3
	chips.process_material = cm
	chips.one_shot = true
	chips.explosiveness = 0.95

	for _i in 2:
		var s := _emitter(30, 1.1, _puff_mesh(puff, 0.95, false))
		var sm := ParticleProcessMaterial.new()
		sm.direction = Vector3(0, 0.5, 1)
		sm.spread = 24.0
		sm.initial_velocity_min = 0.6
		sm.initial_velocity_max = 2.4
		sm.gravity = Vector3(0, 0.9, 0)
		sm.damping_min = 0.6
		sm.damping_max = 1.4
		sm.angle_min = -180.0
		sm.angle_max = 180.0
		sm.scale_min = 0.8
		sm.scale_max = 1.5
		sm.scale_curve = _grow(0.35, 2.3)
		sm.color_ramp = _ramp([Color(0.62, 0.66, 0.74, 0.0), Color(0.62, 0.66, 0.74, 0.34), Color(0.62, 0.66, 0.74, 0.0)])
		s.process_material = sm
		smoke.append(s)

	spray = _emitter(34, 0.42, _puff_mesh(puff, 0.75, true))
	var wm := ParticleProcessMaterial.new()
	wm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	wm.emission_box_extents = Vector3(0.75, 0.05, 0.1)
	wm.direction = Vector3(0, 0.55, 1)
	wm.spread = 14.0
	wm.initial_velocity_min = 3.0
	wm.initial_velocity_max = 7.0
	wm.gravity = Vector3(0, -3, 0)
	wm.angle_min = -180.0
	wm.angle_max = 180.0
	wm.scale_min = 0.6
	wm.scale_max = 1.3
	wm.scale_curve = _grow(0.4, 2.0)
	wm.color_ramp = _ramp([Color(0.6, 0.72, 0.9, 0.0), Color(0.6, 0.72, 0.9, 0.11), Color(0.6, 0.72, 0.9, 0.0)])
	spray.process_material = wm


func _emitter(amount: int, life: float, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.fixed_fps = 60
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 30, 60))
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p)
	return p


func _ramp(colors: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 64
	return t


func _grow(a: float, b: float) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 3.0
	c.add_point(Vector2(0, a))
	c.add_point(Vector2(1, b))
	var t := CurveTexture.new()
	t.curve = c
	t.width = 32
	return t


func _spark_mesh() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.30)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/spark.gdshader")
	q.material = m
	return q


func _chip_mesh() -> Mesh:
	var b := BoxMesh.new()
	b.size = Vector3(0.07, 0.02, 0.10)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/chip.gdshader")
	b.material = m
	return b


func _puff_mesh(tex: Texture2D, size: float, glow: bool) -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.albedo_color = Color(0.55, 0.58, 0.64)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	q.material = m
	return q


## Sparks leave with part of the car's own speed, so they trail behind it rather than stop dead.
func spark_at(point: Vector3, velocity: Vector3, seconds := 0.12) -> void:
	sparks.global_position = point
	var v := velocity.length()
	if v > 0.5 and absf(velocity.y / v) < 0.98:
		sparks.look_at_from_position(point, point + velocity, Vector3.UP)
	var pm := sparks.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = v * 0.45 + 1.0
	pm.initial_velocity_max = v * 0.92 + 4.0
	sparks.emitting = true
	sparks_t = maxf(sparks_t, seconds)


func burst(point: Vector3, velocity: Vector3) -> void:
	chips.global_position = point
	var cm := chips.process_material as ParticleProcessMaterial
	cm.direction = (velocity * 0.7 + Vector3.UP * (3.0 + velocity.length() * 0.10)).normalized()
	cm.initial_velocity_min = velocity.length() * 0.40 + 1.0
	cm.initial_velocity_max = velocity.length() * 0.95 + 3.0
	chips.restart()
	chips.emitting = true


func update(car: PlayerCar, delta: float) -> void:
	sparks_t -= delta
	if sparks_t <= 0.0 and sparks.emitting:
		sparks.emitting = false
	var t := car.get_global_transform_interpolated()
	var w := float(car.meta["track_r"]) * 0.5
	var z := car.base_len * 0.5
	var smoking := car.slide > 0.28 and car.grounded > 0 and absf(car.speed) > 5.0
	for i in 2:
		smoke[i].emitting = smoking
		if smoking:
			smoke[i].global_transform = Transform3D(t.basis, t * Vector3(w * (1.0 if i == 1 else -1.0), 0.12, z))
	var wet := car.speed > 30.0 and car.grounded > 2
	spray.emitting = wet
	if wet:
		spray.global_transform = Transform3D(t.basis, t * Vector3(0, 0.10, z + 0.3))
		spray.amount_ratio = clampf((car.speed - 28.0) / 40.0, 0.2, 1.0)
