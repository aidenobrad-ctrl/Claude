@tool
class_name WaterVolume
extends Node3D
## A box of water. The node's origin is the centre of the water surface;
## [member size] is the footprint (x, z) and depth (y) below the surface.
## Draws its own surface plane with [member material].

@export var size := Vector3(20.0, 4.0, 20.0):
	set(value):
		size = value
		_rebuild()
@export var material: Material:
	set(value):
		material = value
		_rebuild()
## Subdivisions of the surface mesh per side (more = smoother vertex waves later).
@export_range(1, 256) var subdivisions := 8:
	set(value):
		subdivisions = value
		_rebuild()

var _mesh_instance: MeshInstance3D


func _ready() -> void:
	_rebuild()
	var registry := _registry()
	if registry:
		registry.register(self)


func _exit_tree() -> void:
	var registry := _registry()
	if registry:
		registry.unregister(self)


## The WaterSystem autoload, looked up by path so this @tool script also
## compiles in the editor and in -s tool scripts where autoloads don't exist.
func _registry() -> Node:
	if Engine.is_editor_hint() or not is_inside_tree():
		return null
	return get_node_or_null(^"/root/WaterSystem")


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "Surface"
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh_instance, false, Node.INTERNAL_MODE_FRONT)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x, size.z)
	plane.subdivide_width = subdivisions
	plane.subdivide_depth = subdivisions
	_mesh_instance.mesh = plane
	_mesh_instance.material_override = material


## Surface height at [param point] (global), or -INF if outside this volume.
func surface_height_at(point: Vector3) -> float:
	var local := global_transform.affine_inverse() * point
	if absf(local.x) > size.x * 0.5 or absf(local.z) > size.z * 0.5:
		return -INF
	if local.y < -size.y - 0.5:
		return -INF
	return global_position.y


func get_aabb_global() -> AABB:
	return AABB(global_position - Vector3(size.x * 0.5, size.y, size.z * 0.5), size)
