extends Node
## Progress and settings, kept in user://save.json. Autoloaded as Save.

signal changed

const PATH := "user://save.json"

var credits := 0
var best_score := 0
var best_combo := 1.0
var best_speed := 0.0
var best_distance := 0.0
var runs := 0
var car := "hoshida-raiko"
## id -> {levels: {part: int}, paint: html, glow: html}
var owned := {}
var settings := {
	"steer_mode": 0,        # 0 buttons, 1 slider, 2 tilt
	"steer_sens": 1.0,      # steering strength
	"shake": 1.0,           # screen shake, 0 is off
	"assist": true,
	"auto_gas": true,
	"mph": false,
	"haptics": true,
	"sfx": true,
	"quality": 0,           # 0 auto, 1 low, 2 medium, 3 high
	"camera": 0,
	"map": 0,               # an index into Places.ALL
	"lanes": 4,
	"traffic": 1,           # an index into Traffic.LEVELS
}
const CREDIT := 0.06              # credits per point
var path := PATH


func _ready() -> void:
	load_game()


func load_game() -> void:
	if FileAccess.file_exists(path):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
			_apply(json.data)
	if not owned.has("hoshida-raiko"):
		owned["hoshida-raiko"] = fresh("hoshida-raiko")
	if not owned.has(car):
		car = "hoshida-raiko"


func _apply(d: Dictionary) -> void:
	credits = maxi(0, int(d.get("credits", 0)))
	# Up to 1.0.9 points and combos were on a much larger scale ("best_score", "best_combo"), which
	# nobody could beat now, so the records have started again under new names.
	best_score = int(d.get("best_points", 0))
	best_combo = clampf(float(d.get("best_mult", 1.0)), 1.0, 10.0)
	best_speed = float(d.get("best_speed", 0.0))
	best_distance = float(d.get("best_distance", 0.0))
	runs = int(d.get("runs", 0))
	car = str(d.get("car", car))
	var o: Variant = d.get("owned", {})
	if o is Dictionary:
		for id: String in o:
			if not Catalog.CARS.has(id) or not (o[id] is Dictionary):
				continue
			var f := fresh(id)
			var src: Dictionary = o[id]
			var lv: Variant = src.get("levels", {})
			if lv is Dictionary:
				for p in Catalog.PARTS:
					f["levels"][p] = clampi(int(lv.get(p, 0)), 0, Catalog.MAX_LEVEL)
			f["paint"] = str(src.get("paint", f["paint"]))
			f["glow"] = str(src.get("glow", f["glow"]))
			owned[id] = f
	var s: Variant = d.get("settings", {})
	if s is Dictionary:
		for k: String in settings:
			if s.has(k):
				match typeof(settings[k]):
					TYPE_BOOL: settings[k] = bool(s[k])
					TYPE_INT: settings[k] = int(s[k])
					TYPE_FLOAT: settings[k] = float(s[k])
	settings["steer_sens"] = clampf(settings["steer_sens"], 0.5, 1.6)
	settings["shake"] = clampf(settings["shake"], 0.0, 1.5)
	settings["map"] = clampi(settings["map"], 0, Places.ALL.size() - 1)
	settings["lanes"] = clampi(settings["lanes"], 2, 4)
	settings["traffic"] = clampi(settings["traffic"], 0, Traffic.LEVELS.size() - 1)


func save_game() -> void:
	var d := {
		"version": 2, "credits": credits, "best_points": best_score, "best_mult": best_combo, "best_speed": best_speed,
		"best_distance": best_distance, "runs": runs, "car": car, "owned": owned, "settings": settings,
	}
	# Write beside the save and swap it in, so a killed app never leaves half a file.
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write the save: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(d))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


static func fresh(id: String) -> Dictionary:
	var levels := {}
	for p in Catalog.PARTS:
		levels[p] = 0
	return {"levels": levels, "paint": str(CarMeta.CARS[id]["paint"]), "glow": "2b8dfb"}


func garage(id: String) -> Dictionary:
	return owned[id] if owned.has(id) else fresh(id)


func opt(key: String) -> Variant:
	return settings[key]


func set_opt(key: String, value: Variant) -> void:
	settings[key] = value
	save_game()
	changed.emit()


func buy_car(id: String) -> bool:
	var price := int(Catalog.CARS[id]["price"])
	if owned.has(id) or credits < price:
		return false
	credits -= price
	owned[id] = fresh(id)
	car = id
	save_game()
	changed.emit()
	return true


func buy_upgrade(id: String, part: String) -> bool:
	if not owned.has(id):
		return false
	var level := int(owned[id]["levels"][part])
	var price := Catalog.upgrade_price(id, level)
	if price < 0 or credits < price:
		return false
	credits -= price
	owned[id]["levels"][part] = level + 1
	save_game()
	changed.emit()
	return true


## Paint and underglow: changing to a new colour costs credits.
func buy_colour(id: String, key: String, html: String, price: int) -> bool:
	if not owned.has(id) or str(owned[id][key]) == html:
		return false
	if credits < price:
		return false
	credits -= price
	owned[id][key] = html
	save_game()
	changed.emit()
	return true


static func credits_for(score: int) -> int:
	return int(round(score * CREDIT / 10.0) * 10.0)


## Banks a score. `paid` is how much of it was banked before, `done` that the go is over.
## Returns the credits earned.
func bank(score: int, paid: int, combo: float, top_speed: float, distance: float, done: bool) -> int:
	var earned := credits_for(score) - credits_for(paid)
	credits += earned
	if done:
		runs += 1
	best_score = maxi(best_score, score)
	best_combo = maxf(best_combo, combo)
	best_speed = maxf(best_speed, top_speed)
	best_distance = maxf(best_distance, distance)
	save_game()
	changed.emit()
	return earned
