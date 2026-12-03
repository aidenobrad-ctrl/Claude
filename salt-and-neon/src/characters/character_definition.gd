class_name CharacterDefinition
extends Resource
## Everything that makes one playable/NPC character distinct: the model,
## its body size and its movement tuning. Protagonists live in
## data/characters/*.tres.

@export var id: StringName = &"character"
@export var display_name := "Character"
@export_multiline var bio := ""
@export var model_scene: PackedScene
@export var movement: MovementProfile
@export_group("Body")
@export var height := 1.75
@export var capsule_radius := 0.3
@export_group("Animation")
## Ground speed (m/s) each locomotion clip was authored for; drives blending.
@export var anim_walk_speed := 1.6
@export var anim_run_speed := 4.2
@export var anim_sprint_speed := 7.0
@export var anim_swim_speed := 1.4
## Raises the model while swimming so the near-horizontal body sits at the surface.
@export var swim_visual_raise := 0.3
