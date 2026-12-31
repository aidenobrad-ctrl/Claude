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
			if what == "garage_route":
				g.root.add_child(RoutePanel.new())
			if what == "garage_settings":
				g.root.add_child(SettingsPanel.new())
			if what == "garage_cheat":
				var panel := SettingsPanel.new()
				g.root.add_child(panel)
				(panel.find_child("cheat", true, false) as Button).pressed.emit()
				var box: CheatPanel = panel.get_child(panel.get_child_count() - 1)
				box.code.text = str(args.get("code", "free2121"))
				box.enter()
				await wait(0.2)
				for id: String in ["w", "o", "3", "6", "enter"]:
					var at: Vector2 = (box.keys[id] as Button).get_global_rect().get_center()
					print("key %s at %+d, %d" % [id, int(at.x - box.size.x * 0.5), int(at.y)])   # for ci/smoke.sh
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
	r.sim_route = [int(args.get("map", "0")), int(args.get("lanes", "4")), int(args.get("traffic", "1"))]
	var b := Bot.new()
	b.top = float(args.get("top", "62"))
	r.bot = b
	r.add_child(b)
	add_child(r)
	q.watch(r)
	r.cam.mode = 1 if what == "hood" else (2 if what == "bumper" else 0)
	var until := float(args.get("at", "6"))
	r.car.odometer = float(args.get("odo", "0"))
	# Drawing in software is slow, so only the last stretch before the picture is drawn.
	# With the interface showing, Vulkan draws every frame whatever this says, so hide that too.
	RenderingServer.render_loop_enabled = false
	r.hud.visible = false
	while r.clock < until:
		if r.clock > until - 0.5 and not RenderingServer.render_loop_enabled:
			RenderingServer.render_loop_enabled = true
			r.hud.visible = not args.has("clean")
		await get_tree().process_frame
	if what == "focus":
		r.focus = 0.9
		r.combo = 3.4
		r.combo_t = 3.0
		r.use_focus()
		await wait(0.8)
	if what == "crash":
		# Straight into the back of someone, with nobody at the wheel: lost, then the ghost.
		r.bot = null
		for c in r.traffic.cars:
			if c.s > r.car.road_s + 30.0:
				r.car.place(c.s - 16.0, c.u + 0.7, 62.0)
				break
		r.pad.live = false
		for i in int(args.get("frames", "0")):
			await snap("after%d" % i)
			print("car ", r.car.global_position, " seen at ", r.car.get_global_transform_interpolated().origin, " cam ", r.cam.global_position, " visible ", r.car.is_visible_in_tree())
		await wait(0.5)
		await snap("crash0")
		r.car.angular_velocity.y = 3.0
		await wait(1.6)
		await snap("crash1")
		r.lost_t = 5.1
		await wait(1.2)
		await snap("crash2")
	elif what == "results":
		r.score = 48210.0
		r.best_combo = 6.4
		r.close_count = 12
		r.passes = 61
		r.finish()
		await wait(1.0)
		await snap(what)
	elif what == "pause":
		r.hud.toggle_pause()
		await wait(0.4)
		await snap(what)
		get_tree().paused = false
	else:
		if args.has("clean"):
			r.hud.visible = false
			await wait(0.1)
		await snap(what + str(args.get("tag", "")))
	r.queue_free()
	await wait(0.2)
	Engine.time_scale = 1.0
