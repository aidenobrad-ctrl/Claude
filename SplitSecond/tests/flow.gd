extends Node
## Plays through the whole game the way a player would move through it, several times over:
## garage, run, wreck, results, another run, leave early, garage. Watches for leaks.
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
		garage._go()
		await wait(1.2)
		var run := main.get("screen") as Run
		check(run != null and not run.over, "DRIVE starts a run")
		await wait(3.0)
		check(run.car.speed > 25.0 and run.score > 0.0, "the car is moving and scoring: %d km/h, %d" % [int(run.kmh()), int(run.score)])
		var before := Save.credits
		run.score = 20000.0
		run.car.linear_velocity = run.car.global_basis * Vector3(26, 0, -50)     # into the barrier
		for _i in 600:
			await get_tree().process_frame
			if run.over:
				break
		check(run.car.wrecked, "a hard hit wrecks it")
		check(run.over and Save.credits >= before + 1000, "the results pay out: +%d" % (Save.credits - before))
		run.again.emit()
		await wait(1.5)
		var second := main.get("screen") as Run
		check(second != null and second != run and Engine.time_scale > 0.99, "run it back")
		second.hud.toggle_pause()
		await wait(0.3)
		check(get_tree().paused, "paused")
		second.retire()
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
