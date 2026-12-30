extends Node
## Plays through the whole game the way a player would move through it, several times over:
## garage, choose a road, run, crash, ghost, results, another run, leave, garage. Every map and
## lane count gets a turn. Watches for leaks.
##   godot --headless --fixed-fps 60 --path . res://tests/flow.tscn

var bad := 0
var main: Node


func check(ok: bool, what: String) -> void:
	print("  ", "ok    " if ok else "FAIL  ", what)
	if not ok:
		bad += 1


func wait(seconds: float) -> void:
	for _i in int(seconds * 60.0):
		await get_tree().process_frame


func _ready() -> void:
	Save.path = "user://flow.json"
	Save.credits = 1000
	Save.runs = 0
	main = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(main)
	await wait(1.5)
	check(main.get("screen") is Garage, "opens in the garage")
	var nodes := 0
	var memory := 0.0
	for lap in 4:
		var garage := main.get("screen") as Garage
		for _i in Catalog.ORDER.size():
			garage._browse(1)
			await wait(0.1)
		garage.tab = lap % 3
		garage._show_shop()
		garage.index = 0
		garage._show()
		garage.route_b.pressed.emit()
		await wait(0.2)
		var panel: RoutePanel = null
		for c in garage.root.get_children():
			if c is RoutePanel:
				panel = c
		check(panel != null and panel.cards.size() == Places.ALL.size(), "the road panel opens")
		panel.cards[lap].pressed.emit()
		panel.lane_b[lap % 3].pressed.emit()
		panel.load_b[3 - lap].pressed.emit()
		garage.go_back()
		await wait(0.2)
		check(garage.route_name.text == Places.ALL[lap]["name"] and garage.route_note.text.begins_with(str(lap % 3 + 2)), "the garage shows it: %s, %s" % [garage.route_name.text, garage.route_note.text])
		garage._go()
		await wait(1.2)
		var run := main.get("screen") as Run
		check(run != null and not run.over and Road.place == lap and Road.lanes == lap % 3 + 2 and run.traffic.level == Traffic.LEVELS[3 - lap], "DRIVE starts a run on that road")
		var hidden := 0
		for n: GeometryInstance3D in run.find_children("*", "GeometryInstance3D", true, false):
			if n.layers == 0:
				hidden += 1
		check(hidden == 0 and not get_tree().paused and not run.car.ghost and run.car.visual.mat.shader.resource_path.ends_with("/car.gdshader") and not run.fx.sparks.emitting, "nothing is left over from getting ready")
		await wait(3.0)
		check(run.car.speed > 25.0, "the car is moving: %d km/h" % int(run.kmh()))
		var before := Save.credits
		run.score = 20000.0
		run.car.linear_velocity = run.car.global_basis * Vector3(26, 0, -50)     # into the barrier
		await wait(1.0)
		check(not run.over and run.hit_at > 0.0 and run.combo == 1.0, "a hard hit is not the end")
		run.car.global_basis = Basis(Vector3.UP, PI * 0.9) * run.car.global_basis
		run.car.linear_velocity = Vector3.ZERO
		for _i in 420:
			await get_tree().process_frame
			run.pad.live = false
			run.car.angular_velocity = Vector3.ZERO
			if run.restarts > 0:
				break
		check(run.restarts == 1 and run.car.ghost and run.score == 0.0, "left facing the wrong way, it is put back as a ghost")
		check(Save.credits >= before + 1000, "and the score is banked: +%d" % (Save.credits - before))
		run.hud.toggle_pause()
		await wait(0.2)
		run.hud._close_menu()
		run.finish()
		await wait(1.0)
		check(run.over and run.hud.menu != null and run.best_go >= 20000, "ending the run shows the results")
		run.again.emit()
		await wait(1.5)
		var second := main.get("screen") as Run
		check(second != null and second != run and Engine.time_scale > 0.99, "run it back")
		second.hud.toggle_pause()
		await wait(0.3)
		check(get_tree().paused, "paused")
		second.hud._close_menu()
		second.finish()
		await wait(0.3)
		second.leave.emit()
		await wait(1.5)
		check(main.get("screen") is Garage and not get_tree().paused, "back in the garage")
		var n := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var m := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		print("     %d nodes, %.1f MB" % [n, m])
		if lap == 1:
			nodes = n
			memory = m
		if lap == 3:
			check(absi(n - nodes) < 40, "no nodes left behind")
			check(m - memory < 12.0, "memory holds steady")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "no orphans")
	print("flow: %d failed" % bad)
	get_tree().quit(1 if bad else 0)
