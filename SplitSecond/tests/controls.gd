extends Node
## Feeds real multi-touch events through the viewport and checks what the car receives, in all
## three steering modes, plus the save file's round trip.
##   godot --headless --path . res://tests/controls.tscn

var bad := 0
var run: Run


func check(ok: bool, what: String) -> void:
	print("  ", "ok    " if ok else "FAIL  ", what)
	if not ok:
		bad += 1


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = run.pad.get_viewport().get_screen_transform() * p
	e.pressed = down
	Input.parse_input_event(e)


func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = run.pad.get_viewport().get_screen_transform() * p
	Input.parse_input_event(e)


func mid(k: String) -> Vector2:
	return (run.pad.rects[k] as Rect2).get_center()


func settle(n := 6) -> void:
	for _i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


func _ready() -> void:
	Save.path = "user://controls.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	Save.load_game()
	Save.set_opt("steer_mode", 0)
	Save.set_opt("auto_gas", true)
	run = Run.new()
	run.sim_seed = 4
	add_child(run)
	await settle(20)
	var car := run.car
	var pad := run.pad
	check(pad.size.x > 100.0 and pad.rects.size() >= 7, "controls are laid out")
	check(car.in_gas == 1.0, "auto gas holds the throttle")

	print("buttons")
	touch(0, mid("right"), true)
	await settle()
	check(car.in_steer == 1.0, "right steers right")
	touch(1, mid("brake"), true)
	await settle()
	check(car.in_steer == 1.0 and car.in_brake == 1.0 and car.in_gas == 0.0, "a second finger brakes while the first steers")
	touch(2, mid("hand"), true)
	await settle()
	check(car.in_hand and car.in_brake == 1.0 and car.in_steer == 1.0, "a third pulls the handbrake")
	drag(0, mid("left"))
	await settle()
	check(car.in_steer == -1.0, "the thumb slides over to steer left without lifting")
	touch(1, mid("brake"), false)
	touch(2, mid("hand"), false)
	await settle()
	check(car.in_brake == 0.0 and not car.in_hand and car.in_steer == -1.0 and car.in_gas == 1.0, "letting go of two leaves the first alone")
	touch(0, mid("left"), false)
	await settle()
	check(car.in_steer == 0.0, "lifting straightens up")
	touch(0, Vector2(pad.size.x * 0.12, pad.size.y * 0.60), true)
	await settle()
	check(car.in_steer == -1.0, "a thumb above the button still steers")
	touch(0, Vector2(pad.size.x * 0.12, pad.size.y * 0.60), false)
	await settle()

	print("slider")
	Save.set_opt("steer_mode", 1)
	await settle()
	touch(0, mid("slider"), true)
	drag(0, mid("slider") + Vector2(55, 0))
	await settle()
	check(car.in_steer > 0.35 and car.in_steer < 0.65, "half a slide is half lock: %.2f" % car.in_steer)
	drag(0, mid("slider") + Vector2(400, 0))
	await settle()
	check(car.in_steer == 1.0, "full lock at the end")
	drag(0, mid("slider") + Vector2(295, 0))
	await settle()
	check(absf(car.in_steer) < 0.1, "coming back bites at once: %.2f" % car.in_steer)
	touch(0, mid("slider"), false)
	await settle()
	check(car.in_steer == 0.0, "lifting centres it")

	print("tilt")
	Save.set_opt("steer_mode", 2)
	for deg: float in [12.0, -12.0, 40.0, 0.0]:
		# Held in landscape, leaning back 40 degrees; gravity points down the screen.
		var a := deg_to_rad(deg)
		var back := deg_to_rad(40.0)
		Input.set_gravity(Vector3(sin(a), -cos(a) * cos(back), -cos(a) * sin(back)) * 9.81)
		await settle(60)
		var want := signf(deg) * minf(maxf(absf(deg) - 1.2, 0.0) / 24.0, 1.0)
		check(absf(car.in_steer - want) < 0.03, "tilted %d degrees steers %.2f" % [int(deg), car.in_steer])

	print("manual gas")
	Save.set_opt("steer_mode", 0)
	Save.set_opt("auto_gas", false)
	await settle()
	check(car.in_gas == 0.0, "no throttle until asked")
	touch(0, mid("gas"), true)
	await settle()
	check(car.in_gas == 1.0, "the gas pedal works")
	drag(0, mid("brake"))
	await settle()
	check(car.in_gas == 0.0 and car.in_brake == 1.0, "sliding across swaps to the brake")
	touch(0, mid("brake"), false)
	await settle()

	print("buttons along the top")
	var was := run.cam.mode
	touch(0, mid("camera"), true)
	touch(0, mid("camera"), false)
	await settle()
	check(run.cam.mode != was, "camera changes mid-run")
	touch(0, mid("sound"), true)
	touch(0, mid("sound"), false)
	await settle()
	check(not bool(Save.opt("sfx")) and Sfx.muted and not Sfx.player.playing, "one tap silences every effect")
	touch(0, mid("sound"), true)
	touch(0, mid("sound"), false)
	await settle()
	check(bool(Save.opt("sfx")) and Sfx.player.playing, "and one brings them back")
	run.focus = 0.8
	touch(0, mid("focus"), true)
	touch(0, mid("focus"), false)
	for _i in 60:
		await get_tree().process_frame
	check(run.bending and Engine.time_scale < 0.5, "SPLIT slows time: x%.2f" % Engine.time_scale)
	touch(0, mid("focus"), true)
	touch(0, mid("focus"), false)
	for _i in 90:
		await get_tree().process_frame
	check(not run.bending and Engine.time_scale > 0.95, "and again to let go")
	touch(0, mid("pause"), true)
	touch(0, mid("pause"), false)
	await get_tree().process_frame
	await get_tree().process_frame
	check(get_tree().paused, "pause")
	run.hud.toggle_pause()
	check(not get_tree().paused, "resume")

	print("save file")
	Save.credits = 50000
	check(Save.buy_car("hoshida-kiri-rs"), "buy a car")
	check(not Save.buy_car("arcline-vanta"), "cannot buy what costs too much")
	check(Save.buy_upgrade("hoshida-kiri-rs", "tires"), "buy an upgrade")
	check(Save.buy_colour("hoshida-kiri-rs", "paint", "123a8c", Catalog.PAINT_PRICE), "respray")
	Save.set_opt("map", 2)
	Save.set_opt("lanes", 2)
	Save.set_opt("traffic", 3)
	var money := Save.credits
	Save.save_game()
	Save.credits = 0
	Save.owned = {}
	Save.settings["map"] = 0
	Save.settings["lanes"] = 4
	Save.settings["traffic"] = 0
	Save.load_game()
	var g := Save.garage("hoshida-kiri-rs")
	check(Save.credits == money and Save.owned.has("hoshida-kiri-rs") and int(g["levels"]["tires"]) == 1 and str(g["paint"]) == "123a8c", "everything comes back from disk")
	check(int(Save.opt("map")) == 2 and int(Save.opt("lanes")) == 2 and int(Save.opt("traffic")) == 3, "and so does the chosen road")
	Save.settings["map"] = 77
	Save.settings["lanes"] = 9
	Save.settings["traffic"] = -4
	Save.save_game()
	Save.load_game()
	check(int(Save.opt("map")) == Places.ALL.size() - 1 and int(Save.opt("lanes")) == 4 and int(Save.opt("traffic")) == 0, "a road that does not exist becomes one that does")
	var f := FileAccess.open(Save.path, FileAccess.WRITE)
	f.store_string("{\"credits\": \"x\", \"owned\": 5")
	f.close()
	Save.load_game()
	check(Save.owned.has(Catalog.ORDER[0]) and Save.credits >= 0, "a damaged save does not break the game")
	print("controls: %d failed" % bad)
	run.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if bad else 0)
