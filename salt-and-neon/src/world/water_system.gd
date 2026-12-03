## Registry of water bodies (autoload "WaterSystem").
##
## Gameplay asks "how high is the water here?" through get_surface_height(),
## so characters, boats (Phase 2) and the camera share one answer. Phase 9
## adds waves by letting volumes return a time-varying height.
extends Node

var _volumes: Array[WaterVolume] = []


func register(volume: WaterVolume) -> void:
	if volume not in _volumes:
		_volumes.append(volume)


func unregister(volume: WaterVolume) -> void:
	_volumes.erase(volume)


## Surface height of the water containing [param point], or -INF when the
## point is not inside any water volume's footprint and depth range.
func get_surface_height(point: Vector3) -> float:
	var best := -INF
	for v in _volumes:
		var h := v.surface_height_at(point)
		if h > best:
			best = h
	return best


func is_underwater(point: Vector3) -> bool:
	return point.y < get_surface_height(point)
