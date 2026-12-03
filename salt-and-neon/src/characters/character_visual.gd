class_name CharacterVisual
extends Node3D
## Shows a CharacterMotor: instantiates the model from its definition, builds
## an AnimationTree in code, and maps motor state -> animation every frame.
## Kept apart from physics so models can be swapped (Phase 7) or LOD'ed.
##
## Expected clip names (see tools/blender/anim_library.py): idle, walk, run,
## sprint, jump, fall, land, swim_idle, swim.

const LOOPING_CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"sprint", &"fall", &"swim_idle", &"swim"]
const STATE_GROUND := &"ground"
const STATE_JUMP := &"jump"
const STATE_FALL := &"fall"
const STATE_LAND := &"land"
const STATE_SWIM := &"swim"

## Seconds of airtime before the fall pose is shown (hides tiny drops).
@export var fall_pose_delay := 0.18
@export var step_smoothing := 14.0

var motor: CharacterMotor
var model: Node3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var current_state: StringName = STATE_GROUND

var _def: CharacterDefinition
var _step_offset := 0.0
var _swim_raise := 0.0
var _jump_timer := 0.0
var _land_timer := 0.0


func _ready() -> void:
	motor = get_parent() as CharacterMotor
	assert(motor != null, "CharacterVisual must be a child of a CharacterMotor")
	# Run after the motor so facing/offsets use this tick's results.
	process_physics_priority = 10
	motor.jumped.connect(_on_jumped)
	motor.landed.connect(_on_landed)
	motor.stepped.connect(_on_stepped)
	if motor.definition:
		setup(motor.definition)


func setup(def: CharacterDefinition) -> void:
	_def = def
	if model:
		model.queue_free()
	model = def.model_scene.instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	anim_player = _find_animation_player(model)
	if anim_player == null:
		push_error("No AnimationPlayer in %s" % def.model_scene.resource_path)
		return
	for clip in LOOPING_CLIPS:
		if anim_player.has_animation(clip):
			anim_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_build_tree(def)
	rotation.y = motor.facing_yaw


func _build_tree(def: CharacterDefinition) -> void:
	var bt := AnimationNodeBlendTree.new()

	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = def.anim_sprint_speed
	loco.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	loco.add_blend_point(_clip(&"idle"), 0.0, -1, &"idle")
	loco.add_blend_point(_clip(&"walk"), def.anim_walk_speed, -1, &"walk")
	loco.add_blend_point(_clip(&"run"), def.anim_run_speed, -1, &"run")
	loco.add_blend_point(_clip(&"sprint"), def.anim_sprint_speed, -1, &"sprint")
	bt.add_node(&"loco", loco, Vector2(0, 0))
	bt.add_node(&"loco_scale", AnimationNodeTimeScale.new(), Vector2(200, 0))

	var swim := AnimationNodeBlendSpace1D.new()
	swim.min_space = 0.0
	swim.max_space = def.anim_swim_speed
	swim.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	swim.add_blend_point(_clip(&"swim_idle"), 0.0, -1, &"swim_idle")
	swim.add_blend_point(_clip(&"swim"), def.anim_swim_speed, -1, &"swim")
	bt.add_node(&"swim", swim, Vector2(0, 400))
	bt.add_node(&"swim_scale", AnimationNodeTimeScale.new(), Vector2(200, 400))

	bt.add_node(&"jump", _clip(&"jump"), Vector2(0, 100))
	bt.add_node(&"fall", _clip(&"fall"), Vector2(0, 200))
	bt.add_node(&"land", _clip(&"land"), Vector2(0, 300))

	var tr := AnimationNodeTransition.new()
	for input_name in [STATE_GROUND, STATE_JUMP, STATE_FALL, STATE_LAND, STATE_SWIM]:
		tr.add_input(input_name)
	tr.xfade_time = 0.16
	tr.set_input_reset(1, true)
	tr.set_input_reset(3, true)
	bt.add_node(&"state", tr, Vector2(400, 150))

	bt.connect_node(&"loco_scale", 0, &"loco")
	bt.connect_node(&"swim_scale", 0, &"swim")
	bt.connect_node(&"state", 0, &"loco_scale")
	bt.connect_node(&"state", 1, &"jump")
	bt.connect_node(&"state", 2, &"fall")
	bt.connect_node(&"state", 3, &"land")
	bt.connect_node(&"state", 4, &"swim_scale")
	bt.connect_node(&"output", 0, &"state")

	if anim_tree:
		anim_tree.queue_free()
	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	anim_tree.tree_root = bt
	# Sibling of the AnimationPlayer so both resolve tracks from the model root.
	model.add_child(anim_tree)
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	# A Transition node has no active input until one is requested, which
	# leaves the skeleton in its rest pose; request the first state now.
	anim_tree.set(&"parameters/state/transition_request", STATE_GROUND)
	current_state = STATE_GROUND


func _clip(clip_name: StringName) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = clip_name
	return n


func _physics_process(delta: float) -> void:
	if anim_tree == null:
		return
	# Facing is set on the physics tick so physics interpolation smooths it.
	rotation.y = motor.facing_yaw
	_jump_timer = maxf(_jump_timer - delta, 0.0)
	_land_timer = maxf(_land_timer - delta, 0.0)

	var speed := motor.get_horizontal_speed()
	var wanted := STATE_GROUND
	match motor.state:
		CharacterMotor.State.GROUND:
			wanted = STATE_LAND if _land_timer > 0.0 else STATE_GROUND
		CharacterMotor.State.AIR:
			if _jump_timer > 0.0:
				wanted = STATE_JUMP
			elif motor.air_time > fall_pose_delay or motor.velocity.y < -4.0:
				wanted = STATE_FALL
			else:
				wanted = current_state if current_state != STATE_SWIM else STATE_FALL
		CharacterMotor.State.SWIM:
			wanted = STATE_SWIM
		CharacterMotor.State.CLIMB_OUT:
			wanted = STATE_JUMP
	if wanted != current_state:
		anim_tree.set(&"parameters/state/transition_request", wanted)
		current_state = wanted

	anim_tree.set(&"parameters/loco/blend_position", minf(speed, _def.anim_sprint_speed))
	var loco_scale := 1.0
	if speed > _def.anim_sprint_speed:
		loco_scale = speed / _def.anim_sprint_speed
	elif speed > 0.05 and speed < _def.anim_walk_speed:
		loco_scale = clampf(speed / _def.anim_walk_speed, 0.55, 1.0)
	anim_tree.set(&"parameters/loco_scale/scale", loco_scale)
	anim_tree.set(&"parameters/swim/blend_position", minf(speed, _def.anim_swim_speed))
	anim_tree.set(&"parameters/swim_scale/scale", maxf(1.0, speed / _def.anim_swim_speed))

	# Visual offsets: ease out step-ups, lift the body while swimming forward.
	_step_offset *= exp(-step_smoothing * delta)
	var raise_target := 0.0
	if motor.state == CharacterMotor.State.SWIM:
		raise_target = _def.swim_visual_raise * clampf(speed / _def.anim_swim_speed, 0.0, 1.0)
	_swim_raise = lerpf(_swim_raise, raise_target, 1.0 - exp(-4.0 * delta))
	model.position.y = _step_offset + _swim_raise


func _on_jumped() -> void:
	_jump_timer = 0.3


func _on_landed(impact: float, hard: bool) -> void:
	if hard:
		_land_timer = 0.45
	elif impact > 6.5 and motor.get_horizontal_speed() < 2.5:
		_land_timer = 0.25


func _on_stepped(height: float) -> void:
	_step_offset -= height


static func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null
