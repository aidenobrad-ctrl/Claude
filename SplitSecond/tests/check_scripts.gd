extends SceneTree
## Loads every script and shader in the project and fails if any does not compile.
##   godot --headless --path . -s tests/check_scripts.gd

var bad := 0
var seen := 0


func _initialize() -> void:
	_walk("res://")
	print("checked %d scripts and shaders, %d failed" % [seen, bad])
	quit(1 if bad > 0 else 0)


func _walk(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		var p := dir.path_join(f)
		if f.ends_with(".gd"):
			seen += 1
			var s: GDScript = load(p)
			if s == null or not s.can_instantiate():
				bad += 1
				printerr("FAILED ", p)
		elif f.ends_with(".gdshader"):
			seen += 1
			var sh: Shader = load(p)
			if sh == null or sh.get_mode() < 0:
				bad += 1
				printerr("FAILED ", p)
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d != "tools" and d != "build":
			_walk(dir.path_join(d))
