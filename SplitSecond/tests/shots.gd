extends Node
## Renders the game to PNGs, for eyeballing.
##   godot --path . res://tests/shots.tscn -- out=/tmp/x what=garage,chase,hood [car=id] [at=6] [seed=3]

const Bot := preload("res://tests/bot.gd")
var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Save.path = "user://shots.json"
	Save.credits = 128400
	for id: String in Catalog.ORDER.slice(0, 5):
		Save.owned[id] = Save.fresh(id)
	Save.owned["hoshida-raiko"]["levels"]["engine"] = 3
	Save.owned["hoshida-raiko"]["levels"]["tires"] = 1
	Save.car = args.get("car", "halden-aster-gt")
	if args.has("glow"):
		Save.owned[Save.car]["glow"] = args["glow"]
	Save.settings["quality"] = 3
	Save.settings["steer_mode"] = int(args.get("steer", "0"))
	Save.settings["auto_gas"] = args.get("auto", "1") == "1"
	_go()


func snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.save_png("%s/%s.png" % [args.get("out", "/tmp"), file])
	print("saved %s  %d draws  %d k triangles  %d MB video" % [file, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576)])


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _go() -> void:
	var q := Quality.new()
	add_child(q)
	for what: String in str(args.get("what", "garage")).split(","):
		if what.begins_with("garage"):
			var g := Garage.new()
			add_child(g)
			q.watch(g)
			if what == "garage_paint":
				g.tab = 1
				g._show_shop()
			if what == "garage_glow":
				g.tab = 2
				g._show_shop()
			if what == "garage_settings":
				g.root.add_child(SettingsPanel.new())
			g.turn = float(args.get("turn", "2.5"))
			await wait(1.2)
			await snap(what)
			g.queue_free()
			await wait(0.2)
		else:
			await _run(what, q)
	get_tree().quit()


func _run(what: String, q: Quality) -> void:
	var r := Run.new()
	r.sim_seed = int(args.get("seed", "3"))
	var b := Bot.new()
	b.top = float(args.get("top", "62"))
	r.bot = b
	r.add_child(b)
	add_child(r)
	q.watch(r)
	r.cam.mode = 1 if what == "hood" else (2 if what == "bumper" else 0)
	var until := float(args.get("at", "6"))
	r.car.odometer = float(args.get("odo", "0"))
	while r.clock < until:
		await get_tree().process_frame
	if what == "focus":
		r.focus = 0.9
		r.combo = 7
		r.combo_t = 4.0
		r.use_focus()
		await wait(0.8)
	if what == "crash":
		r.bot = null
		for c in r.traffic.cars:
			if c.s > r.car.road_s + 30.0:
				r.car.place(c.s - 16.0, c.u + 0.7, 62.0)
				break
		r.car.in_steer = 0.0
		var t := 0.0
		while not r.car.wrecked and t < 3.0:
			await get_tree().process_frame
			t += 0.016
		for i in 4:
			await wait(0.45)
			await snap("crash%d" % i)
	elif what == "results":
		r.score = 48210.0
		r.best_combo = 14
		r.near_count = 12
		r.finish()
		await wait(1.0)
		await snap(what)
	elif what == "pause":
		r.hud.toggle_pause()
		await wait(0.4)
		await snap(what)
		get_tree().paused = false
	else:
		await snap(what)
	r.queue_free()
	await wait(0.2)
	Engine.time_scale = 1.0
