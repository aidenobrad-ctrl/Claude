class_name MovementProfile
extends Resource
## Tunable on-foot movement numbers for one character. Speeds in m/s,
## accelerations in m/s², times in seconds, distances in metres.

@export_group("Ground")
@export var walk_speed := 1.6
@export var run_speed := 4.2
@export var sprint_speed := 7.0
## Analog stick deflection below which the character walks.
@export_range(0.0, 1.0) var walk_input_threshold := 0.55
@export var ground_accel := 24.0
@export var ground_decel := 30.0
## Extra acceleration used when reversing direction (reduces skating).
@export var turn_accel := 40.0
@export var sprint_accel := 14.0
## How fast the body turns to face movement (higher = snappier).
@export var turn_rate := 12.0
@export_range(0.0, 1.0) var wade_speed_factor := 0.65

@export_group("Steps & slopes")
@export var step_height := 0.36
@export_range(0.0, 89.0) var max_slope_degrees := 46.0
@export var floor_snap := 0.4

@export_group("Jump & air")
@export var jump_height := 1.1
@export var gravity_scale := 1.0
## Gravity multiplier while falling (snappier arcs).
@export var fall_gravity_mult := 1.6
## Gravity multiplier while rising after the jump button is released.
@export var jump_cut_gravity_mult := 2.8
@export var air_accel := 7.0
@export var terminal_velocity := 45.0
@export var coyote_time := 0.12
@export var jump_buffer := 0.14
@export var jump_cooldown := 0.18
## Landing faster than this (m/s) triggers a stumble; Phase 5 adds damage.
@export var hard_land_speed := 12.0
@export var hard_land_recovery := 0.45

@export_group("Swimming")
@export var swim_speed := 1.4
@export var swim_sprint_speed := 2.6
@export var swim_accel := 4.0
@export var swim_decel := 3.0
## Feet depth below the surface at which swimming starts / stops.
@export var swim_enter_depth := 1.25
@export var swim_exit_depth := 1.1
## Where the feet float below the surface while swimming.
@export var swim_float_depth := 1.2
@export var buoyancy := 18.0
@export var water_drag := 3.5
## Max ledge height above the water that "jump" can climb out onto.
@export var climb_out_max_height := 1.3
@export var climb_out_time := 0.6

@export_group("Stamina")
@export var stamina_max := 100.0
@export var sprint_drain := 12.0
@export var swim_sprint_drain := 15.0
@export var stamina_regen := 20.0
@export var stamina_regen_delay := 0.8
## After running dry, sprinting unlocks again at this much stamina.
@export var stamina_recover_threshold := 25.0
