class_name Traffic
extends Node3D
## Fills the road with traffic. Every car keeps to its lane for good, so what you see ahead is
## what you will get. Drivers follow whoever is in front (the IDM car-following model), and
## they never make a wall: a driver who would close the last open lane hangs back until there
## is a way through again.

## How heavy the traffic is: cars per kilometre in each lane, at the start of a run and once it
## has filled up, how fast it moves, and the time gap drivers leave.
const LEVELS := [
	{"name": "LIGHT", "note": "Room to breathe", "from": 5.0, "to": 7.5, "pace": 1.06, "gap": 1.1},
	{"name": "NORMAL", "note": "A busy evening", "from": 8.0, "to": 12.0, "pace": 1.0, "gap": 1.0},
	{"name": "HEAVY", "note": "Gaps close fast", "from": 13.0, "to": 17.0, "pace": 0.92, "gap": 0.85},
	{"name": "RUSH HOUR", "note": "Bumper to bumper", "from": 19.0, "to": 23.0, "pace": 0.80, "gap": 0.62},
]
const BEHIND := 110.0
const MOST := 58                  # cars on the road at once
const FILL := 7000.0              # metres until the traffic is at its heaviest
## Cruising speed by lane, fast lane first, for two, three and four lanes. With fewer lanes the
## speeds sit closer together, because cars drawing level leave no way past.
const PACE := {2: [29.5, 28.0], 3: [33.0, 30.0, 27.0], 4: [35.5, 32.0, 28.5, 25.0]}
## Metres of road within which there is always at least one lane open, by number of lanes.
const OPEN := {2: 21.0, 3: 16.0, 4: 13.0}
const MIX := {
	"halden-linea": 7, "aurelle-pico": 4, "nordvik-kyst-sport": 4, "nordvik-varg": 4,
	"ironbark-ridgeback": 3, "stallworth-prairie": 3, "stallworth-courier": 4, "ironbark-hauler": 5,
}

var road: Road
var player: PlayerCar
var level: Dictionary = LEVELS[1]
var rng := RandomNumberGenerator.new()
var pool: Array[TrafficCar] = []
var cars: Array[TrafficCar] = []  # kept in order along the road, rearmost first
var ahead_m := 640.0
var open_m := 13.0
var pace: Array = PACE[4]
var next_gap := 40.0
var tick := 0


func build(r: Road, p: PlayerCar, world_seed: int, heavy := 1) -> void:
	road = r
	player = p
	level = LEVELS[clampi(heavy, 0, LEVELS.size() - 1)]
	open_m = OPEN[Road.lanes]
	pace = PACE[Road.lanes]
	rng.seed = world_seed + 99
	# Look as far ahead as the number of cars allows, up to 640 m.
	var per_km := density(1e9)
	ahead_m = clampf(MOST / per_km * 1000.0 - BEHIND, 430.0, 640.0)
	var need := minf(per_km * (ahead_m + BEHIND) / 1000.0 * 1.25 + 6.0, MOST)
	var parts := 0
	for kind: String in MIX:
		parts += int(MIX[kind])
	for kind: String in MIX:
		for _i in maxi(1, int(round(need * int(MIX[kind]) / parts))):
			var c := TrafficCar.new()
			c.setup(kind)
			add_child(c)
			pool.append(c)
	var s := player.road_s + 95.0
	while s < player.road_s + ahead_m:
		_row(s)
		s += next_gap


## Cars per kilometre of road, all lanes together, after so many metres.
func density(metres: float) -> float:
	var one := lerpf(level["from"], level["to"], clampf(metres / FILL, 0.0, 1.0))
	# Two lanes with a gap always left open simply cannot hold as many.
	return minf(one * Road.lanes, 1000.0 / (open_m * 1.15 + 4.0) * (Road.lanes - 1.0))


## The next car or pair of cars, near road position s.
func _row(s: float) -> void:
	var pair := Road.lanes > 2 and rng.randf() < 0.34
	next_gap = (2.0 if pair else 1.0) * 1000.0 / density(player.odometer) * rng.randf_range(0.62, 1.38)
	var order: Array = range(Road.lanes)
	for _i in 2 if pair else 1:
		# Start with a lane picked at random, and settle for another if that one is taken.
		var from := s + rng.randf_range(-6.0, 6.0)
		while not order.is_empty():
			var lane: int = order.pop_at(rng.randi() % order.size())
			if spawn(from, lane):
				break


## Trucks keep to the slow side.
static func truck_lane(lane: int) -> bool:
	return lane >= maxi(Road.lanes - 2, 1)


func spawn(s: float, lane: int, speed := -1.0) -> TrafficCar:
	if cars.size() >= MOST or not lane_free(lane, s, 13.0, 13.0) or fills_wall(lane, s):
		return null
	var pick: Array[TrafficCar] = []
	for c in pool:
		if not c.active and (not c.truck or truck_lane(lane)):
			pick.append(c)
	if pick.is_empty():
		return null
	var c: TrafficCar = pick[rng.randi() % pick.size()]
	var v: float = speed if speed > 0.0 else float(pace[lane]) * float(level["pace"]) * rng.randf_range(0.95, 1.05) * (0.95 if c.truck else 1.0)
	# Never arrive faster than the driver could brake for whatever is already ahead.
	var room := 400.0
	var lead_v := v
	for o in cars:
		if o.lane == lane and o.s > s and o.s - s - o.half_l - c.half_l < room:
			room = o.s - s - o.half_l - c.half_l
			lead_v = o.v
	if not player.ghost and player.road_s > s and absf(player.road_u - Road.lane_u(lane)) < 2.6 and player.road_s - s - 5.0 < room:
		room = player.road_s - s - 5.0
		lead_v = maxf(player.speed, 0.0)
	var start := minf(v, sqrt(lead_v * lead_v + 2.0 * 2.5 * maxf(room - 8.0, 0.0)))
	c.launch(road, s, lane, v, rng)
	c.v = start
	var at := cars.size()
	while at > 0 and cars[at - 1].s > s:
		at -= 1
	cars.insert(at, c)
	return c


func lane_free(lane: int, s: float, back: float, front: float) -> bool:
	for c in cars:
		if c.lane != lane and not (c.state == TrafficCar.LOOSE and absf(c.u - Road.lane_u(lane)) < 3.6):
			continue
		var d := c.s - s
		var reach := c.half_l + 2.6
		if d > -back - reach and d < front + reach:
			return false
	return true


## Would a car in this lane, here, close the last open lane?
func fills_wall(lane: int, s: float) -> bool:
	var mask := 1 << lane
	for c in cars:
		if absf(c.s - s) < open_m + 6.0:
			mask |= 1 << c.lane
	return mask == (1 << Road.lanes) - 1


func _physics_process(dt: float) -> void:
	if road == null:
		return
	tick += 1
	# A quarter of the traffic is stepped each tick: 30 Hz each, spread evenly.
	for c in cars:
		if c.slot % 4 == tick % 4:
			_step(c, dt * 4.0)
	_sort()
	if tick % 12 == 0:
		_recycle()


## Cars rarely swap places, so one pass of insertion sort keeps the list in order for next to
## nothing, and everyone finds who is ahead by looking a few places along.
func _sort() -> void:
	for i in range(1, cars.size()):
		var c := cars[i]
		var j := i
		while j > 0 and cars[j - 1].s > c.s:
			cars[j] = cars[j - 1]
			j -= 1
		if j != i:
			cars[j] = c
	for i in cars.size():
		cars[i].place = i


func _step(c: TrafficCar, dt: float) -> void:
	var near := absf(c.s - player.road_s) < 70.0
	c.lights(dt, near)
	if c.state == TrafficCar.LOOSE:
		road.project(c.global_position, c.s)
		c.s = road.pr_s
		c.u = road.pr_u
		c.v = maxf(0.0, c.linear_velocity.dot(Road.forward(road.pr_heading)))
		c.lane = Road.lane_of(c.u)
		return
	_think(c)
	c.drive(road, dt)


func _think(c: TrafficCar) -> void:
	# Follow whoever is ahead in this lane.
	var gap := 400.0
	var lead_v := c.v_want
	# And hang back rather than close the last open lane: the car ahead that would complete the
	# wall counts as one to follow, at the length of road that must stay open.
	var others := 1 << c.lane
	var full := (1 << Road.lanes) - 1
	var hold := 400.0
	var hold_v := 0.0
	for i in range(c.place + 1, cars.size()):
		var o := cars[i]
		var d := o.s - c.s
		if d > 160.0:
			break
		if o.state == TrafficCar.LOOSE:
			if absf(o.u - c.u) < o.half_w + c.half_w + 1.4 and d - o.half_l - c.half_l < gap:
				gap = d - o.half_l - c.half_l
				lead_v = o.v
			continue
		if o.lane == c.lane and d - o.half_l - c.half_l < gap:
			gap = d - o.half_l - c.half_l
			lead_v = o.v
		if others != full:
			others |= 1 << o.lane
			if others == full:
				hold = d - open_m - 3.0
				hold_v = o.v
	var pd := player.road_s - c.s
	if not player.ghost and pd > 0.0 and pd < 160.0 and absf(player.road_u - c.u) < c.half_w + 1.5:
		var g := pd - c.half_l - 2.3
		if g < gap:
			gap = g
			lead_v = maxf(0.0, player.speed)
	var v0 := maxf(c.v_want, 6.0)
	var a_max := 1.8
	var dv := c.v - lead_v
	var want := 3.0 + c.v * float(level["gap"]) + c.v * dv / (2.0 * sqrt(a_max * 2.8))
	var free := 1.0 - pow(c.v / v0, 4.0)
	var acc := a_max * (free - pow(maxf(want, 2.0) / maxf(gap, 0.5), 2.0))
	# When the usual following distance is not enough, brake as hard as it takes.
	if dv > 0.0:
		var need := dv * dv / (2.0 * maxf(gap - 1.5, 0.3))
		if need > 3.5:
			acc = minf(acc, -need * 1.15)
	c.acc = clampf(acc, -13.0, 1.8)
	if hold < 60.0:
		# Close up to the open stretch smoothly and sit there, matching speed.
		var ease := clampf((hold_v - c.v) * 0.9 + clampf(hold, -12.0, 40.0) * 0.16, -4.5, 1.8)
		c.acc = minf(c.acc, ease)


func _recycle() -> void:
	var ps := player.road_s
	var front := ps
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if c.gone or c.s < ps - BEHIND or c.s > ps + ahead_m + 160.0:
			c.retire()
			cars.remove_at(i)
			continue
		front = maxf(front, c.s)
	for i in cars.size():
		cars[i].place = i
	if ps + ahead_m - front > next_gap:
		_row(maxf(front + next_gap, ps + 400.0))
	# Loitering? Then the traffic catches up from behind.
	if player.speed < 24.0 and rng.randf() < 0.06:
		var lane := rng.randi() % Road.lanes
		if lane_free(lane, ps - 95.0, 30.0, 40.0):
			spawn(ps - 95.0, lane)


## Is there a stretch with a car in every lane? Used by the tests.
func wall_ahead(from_s: float, to_s: float, span: float) -> bool:
	for i in cars.size():
		var c := cars[i]
		if c.s < from_s or c.s > to_s:
			continue
		var mask := 0
		for j in range(i, cars.size()):
			if cars[j].s - c.s >= span:
				break
			if cars[j].state != TrafficCar.LOOSE:
				mask |= 1 << cars[j].lane
		if mask == (1 << Road.lanes) - 1:
			return true
	return false


func shift(offset: Vector3) -> void:
	for c in cars:
		c.global_position -= offset
