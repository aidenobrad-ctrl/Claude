class_name Warmup
extends RefCounted
## Gets a phone's graphics driver to compile what a run draws while the screen is still faded
## out. The first time after an install that can take seconds. All in one frame, the game would
## freeze and Android would call it unresponsive, so each kind of object gets a frame of its
## own. Things that first show up in a crash (the ghost car, sparks, smoke) are drawn once too,
## or the first crash would stutter. Drivers remember, so later this takes a few quick frames.

static var done := {}


## Call straight after adding the run to the tree, before it is drawn, and await it.
static func go(run: Run) -> void:
	if done.has(Road.place):
		return
	done[Road.place] = true
	var tree := run.get_tree()
	var kinds := {}
	var layers := {}
	for n: GeometryInstance3D in run.find_children("*", "GeometryInstance3D", true, false):
		layers[n] = n.layers
		n.layers = 0
		if not (n is GPUParticles3D):
			var k := _kind(n)
			if not kinds.has(k):
				kinds[k] = []
			kinds[k].append(n)
	# Two frames for the camera to find its place, then hold everything still.
	await tree.process_frame
	await tree.process_frame
	if not is_instance_valid(run) or not run.is_inside_tree():
		return
	tree.paused = true
	for k: String in kinds:
		for n: GeometryInstance3D in kinds[k]:
			n.layers = layers[n]
		await tree.process_frame

	var emitters: Array[GPUParticles3D] = []
	for n: GeometryInstance3D in layers:
		if n is GPUParticles3D:
			emitters.append(n)
	run.fx.process_mode = Node.PROCESS_MODE_ALWAYS
	for p in emitters:
		p.layers = layers[p]
		p.global_position = run.car.global_position
		p.emitting = true
		await tree.process_frame
	run.car.visual.set_ghost(true)
	for _i in 3:
		await tree.process_frame
	run.car.visual.set_ghost(false)
	for p in emitters:
		p.restart()
		p.emitting = false
	run.fx.process_mode = Node.PROCESS_MODE_INHERIT
	await tree.process_frame
	tree.paused = false


## Objects of one kind share their shaders, so compiling one compiles them all.
static func _kind(n: GeometryInstance3D) -> String:
	var mesh: Mesh = null
	if n is MeshInstance3D:
		mesh = (n as MeshInstance3D).mesh
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
		mesh = (n as MultiMeshInstance3D).multimesh.mesh
	var s := n.get_class()
	if mesh:
		for i in mesh.get_surface_count():
			var m := n.material_override
			if m == null and n is MeshInstance3D:
				m = (n as MeshInstance3D).get_active_material(i)
			if m == null:
				m = mesh.surface_get_material(i)
			s += " " + ((m as ShaderMaterial).shader.resource_path if m is ShaderMaterial else str(m))
	return s
