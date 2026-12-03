class_name CameraProfile
extends Resource
## Third-person camera tuning. Angles in degrees, distances in metres.

@export_group("Framing")
@export var distance := 3.6
@export var min_distance := 1.6
@export var max_distance := 7.0
@export var zoom_step := 0.5
@export var pivot_height := 1.55
@export var swim_pivot_height := 0.95
@export var shoulder_offset := 0.35
@export var fov := 70.0
@export var sprint_fov_add := 8.0

@export_group("Orbit")
@export var mouse_sensitivity := 0.12
@export var stick_speed := 160.0
@export var invert_y := false
@export var min_pitch := -70.0
@export var max_pitch := 50.0

@export_group("Follow")
## Exponential smoothing rates (1/s). Higher = tighter follow.
@export var follow_rate_xz := 16.0
@export var follow_rate_y := 9.0
@export var zoom_rate := 10.0
@export var fov_rate := 6.0

@export_group("Auto recenter")
@export var recenter_enabled := true
@export var recenter_delay := 1.8
## Degrees per second at full run speed.
@export var recenter_speed := 70.0
@export var recenter_min_speed := 2.0

@export_group("Collision")
@export var probe_radius := 0.22
## Shrink instantly toward obstacles, then ease back out at this rate.
@export var collision_recover_rate := 4.0
@export var min_water_clearance := 0.25
