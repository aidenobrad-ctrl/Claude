class_name Traffic
extends Node3D
## Fills the road with traffic that behaves: each driver follows the car ahead (the IDM
## car-following model), signals for at least 1.2 s before changing lanes, and never makes
## a wall. Every spawn and lane change must leave a lane open, and a "wall breaker" watches
## for cars drifting level in all four lanes and has two of them speed up and ease off.

const AHEAD := 640.0
const BEHIND := 110.0
const MIN_SIGNAL := 1.3
const WALL_SPAN := 13.0           # four lanes filled within this many metres is a wall
const LANE_V := [35.5, 32.0, 28.5, 25.0]
const MIX := {
	"halden-linea": 7, "aurelle-pico": 4, "nordvik-kyst-sport": 4, "nordvik-varg": 4,
	"ironbark-ridgeback": 3, "stallworth-prairie": 3, "stallworth-courier": 4, "ironbark-hauler": 5,
}

var road: Road
var player: PlayerCar
var rng := RandomNumberGenerator.new()
var pool: Array[TrafficCar] = []
var cars: Array[TrafficCar] = []
var density := 0.85
var next_gap := 40.0
var tick := 0
var clock := 0.0
var wall_t := 0.0
var look := 0


func build(r: Road, p: PlayerCar, world_seed: int) -> void:
	road = r
	player = p
	rng.seed = world_seed + 99
	for kind: String in MIX:
		for _i in int(MIX[kind]):
			var c := TrafficCar.new()
			c.setup(kind)
			add_child(c)
			pool.append(c)
	var s := player.road_s + 95.0
	while s < player.road_s + AHEAD:
		_row(s)
		s += next_gap


## One row of one or two cars (never more), at road position s.
func _row(s: float) -> void:
	next_gap = rng.randf_range(24.0, 58.0) / density
	var n := 1 if rng.randf() > 0.42 * density else 2
	var lanes := [0, 1, 2, 3]
	for _i in n:
		var lane: int = lanes.pop_at(rng.randi() % lanes.size())
		spawn(s + rng.randf_range(-6.0, 6.0), lane)


func spawn(s: float, lane: int, speed := -1.0) -> TrafficCar:
	if not lane_free(lane, s, 13.0, 13.0, null) or fills_wall(lane, s, LANE_V[lane] if speed < 0.0 else speed, null):
		return null
	var pick: Array[TrafficCar] = []
	for c in pool:
		if not c.active and not (c.truck and lane < 2):
			pick.append(c)
	if pick.is_empty():
		return null
	var c: TrafficCar = pick[rng.randi() % pick.size()]
	var v: float = speed if speed > 0.0 else LANE_V[lane] * rng.randf_range(0.93, 1.07) * (0.94 if c.truck else 1.0)
	# Never arrive faster than the driver could brake for whatever is already ahead.
	var room := 400.0
	var lead_v := v
	for o in cars:
		if (o.lane == lane or o.to_lane == lane) and o.s > s and o.s - s - o.half_l - c.half_l < room:
			room = o.s - s - o.half_l - c.half_l
			lead_v = o.v
	if player.road_s > s and absf(player.road_u - Road.lane_u(lane)) < 2.6 and player.road_s - s - 5.0 < room:
		room = player.road_s - s - 5.0
		lead_v = maxf(player.speed, 0.0)
	var start := minf(v, sqrt(lead_v * lead_v + 2.0 * 2.5 * maxf(room - 8.0, 0.0)))
	c.launch(road, s, lane, v, rng)
	c.v = start
	cars.append(c)
	return c


func lane_free(lane: int, s: float, back: float, front: float, skip: TrafficCar) -> bool:
	for c in cars:
		if c == skip:
			continue
		if c.lane != lane and c.to_lane != lane:
			continue
		var d := c.s - s
		var reach := c.half_l + (skip.half_l if skip else 2.6)
		if d > -back - reach and d < front + reach:
			return false
	return true


## Would a car in this lane, here, close the last open lane, now or in the next few seconds?
func fills_wall(lane: int, s: float, v: float, skip: TrafficCar) -> bool:
	for ahead: float in [0.0, 1.5, 3.0]:
		var mask := 1 << lane
		for c in cars:
			if c != skip and absf(c.s - s + (c.v - v) * ahead) < WALL_SPAN + 7.0:
				mask |= (1 << c.lane) | (1 << c.to_lane)
		if mask == 15:
			return true
	return false


func _physics_process(dt: float) -> void:
	if road == null:
		return
	tick += 1
	clock += dt
	# The road fills up as the run goes on.
	density = lerpf(0.85, 1.3, clampf(player.odometer / 7000.0, 0.0, 1.0))
	# A quarter of the traffic is stepped each tick: 30 Hz each, spread evenly.
	var phase := tick % 4
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if i % 4 != phase:
			continue
		_step(c, dt * 4.0)
	wall_t -= dt
	if wall_t <= 0.0:
		wall_t = 0.1
		_break_walls()
	if tick % 12 == 0:
		_recycle()


func _step(c: TrafficCar, dt: float) -> void:
	var near := absf(c.s - player.road_s) < 70.0
	c.lights(dt, near)
	if c.state == TrafficCar.LOOSE:
		road.project(c.global_position, c.s)
		c.s = road.pr_s
		c.u = road.pr_u
		c.v = maxf(0.0, c.linear_velocity.dot(Road.forward(road.pr_heading)))
		c.lane = Road.lane_of(c.u)
		c.to_lane = c.lane
		return
	c.timer -= dt
	_think(c)
	c.drive(road, dt)


func _think(c: TrafficCar) -> void:
	# Follow whoever is ahead in this lane, or in the lane being joined.
	var gap := 400.0
	var lead_v := c.v_want
	for o in cars:
		if o == c:
			continue
		var d := o.s - c.s
		if d <= 0.0 or d > 160.0:
			continue
		var same := o.lane == c.lane or o.to_lane == c.lane
		if c.state == TrafficCar.CHANGE:
			same = same or o.lane == c.to_lane or o.to_lane == c.to_lane
		if o.state == TrafficCar.LOOSE:
			same = absf(o.u - c.u) < o.half_w + c.half_w + 1.4
		if same:
			var g := d - o.half_l - c.half_l
			if g < gap:
				gap = g
				lead_v = o.v
	var pd := player.road_s - c.s
	if pd > 0.0 and pd < 160.0 and absf(player.road_u - c.u) < c.half_w + 1.5:
		var g := pd - c.half_l - 2.3
		if g < gap:
			gap = g
			lead_v = maxf(0.0, player.speed)
	var v0 := maxf(c.v_want + c.nudge, 6.0)
	var a_max := 1.8
	var dv := c.v - lead_v
	var want := 3.0 + c.v * 1.05 + c.v * dv / (2.0 * sqrt(a_max * 2.8))
	var acc := a_max * (1.0 - pow(c.v / v0, 4.0) - pow(maxf(want, 2.0) / maxf(gap, 0.5), 2.0))
	# When the usual following distance is not enough, brake as hard as it takes.
	if dv > 0.0:
		var need := dv * dv / (2.0 * maxf(gap - 1.5, 0.3))
		if need > 3.5:
			acc = minf(acc, -need * 1.15)
	c.acc = clampf(acc, -13.0, 1.8)

	match c.state:
		TrafficCar.CRUISE:
			if c.timer <= 0.0:
				c.timer = rng.randf_range(2.5, 7.0)
				_consider_change(c, gap, lead_v)
		TrafficCar.SIGNAL:
			# Signal long enough to be read, then go only if the space is still there.
			if c.signalled >= MIN_SIGNAL and c.timer <= 0.0:
				if can_join(c, c.to_lane):
					c.state = TrafficCar.CHANGE
					c.change_t = 0.0
					c.change_len = rng.randf_range(2.6, 3.4)
					c.u_from = c.u
				elif c.signalled > 5.0:
					c.state = TrafficCar.CRUISE
					c.to_lane = c.lane
					c.set_blink(0)
					c.timer = rng.randf_range(3.0, 7.0)
		_:
			pass
	if c.state == TrafficCar.CRUISE and c.blink_dir != 0:
		c.set_blink(0)


func _consider_change(c: TrafficCar, gap: float, lead_v: float) -> void:
	var slow_lead := gap < 45.0 and lead_v < c.v_want - 1.0
	if not slow_lead and rng.randf() > 0.30:
		return
	var dirs := [-1, 1]
	if not slow_lead and rng.randf() < 0.5:
		dirs.reverse()
	for d: int in dirs:
		var l := c.lane + d
		if l < 0 or l >= Road.LANES or (c.truck and l < 2):
			continue
		if can_join(c, l):
			c.to_lane = l
			c.state = TrafficCar.SIGNAL
			c.timer = rng.randf_range(MIN_SIGNAL, 2.2)
			c.set_blink(d)
			return


func can_join(c: TrafficCar, lane: int) -> bool:
	if fills_wall(lane, c.s, c.v, c):
		return false
	for o in cars:
		if o == c or (o.lane != lane and o.to_lane != lane):
			continue
		var d := o.s - c.s
		var reach := o.half_l + c.half_l
		var closing := (c.v - o.v) if d > 0.0 else (o.v - c.v)
		if absf(d) < reach + 7.0 + maxf(0.0, closing) * 2.5:
			return false
	# Look in the mirror: never swerve into the player's side, or right under their nose.
	var pd := player.road_s - c.s
	if absf(player.road_u - Road.lane_u(lane)) < 3.0:
		var closing := player.speed - c.v
		if absf(pd) < c.half_l + 5.0:
			return false
		if pd < 0.0 and closing > 0.0 and -pd / closing < 0.9:
			return false
	return true


## Cars at different speeds can still drift level. When all four lanes are filled within a short
## stretch, or will be a few seconds from now, the front car presses on and the rear one eases
## off until there is a way through.
func _break_walls() -> void:
	look = (look + 1) % 3
	if look == 0:
		for c in cars:
			c.nudge = move_toward(c.nudge, 0.0, 1.2)
	var ahead := look * 1.5
	var row := cars.duplicate()
	row.sort_custom(func(a: TrafficCar, b: TrafficCar) -> bool: return a.s + a.v * ahead < b.s + b.v * ahead)
	var n := row.size()
	for i in n:
		var from: float = row[i].s + row[i].v * ahead
		var mask := 0
		var rear: TrafficCar = null
		var front: TrafficCar = null
		for j in range(i, n):
			var c := row[j] as TrafficCar
			if c.s + c.v * ahead - from > WALL_SPAN + 11.0:
				break
			mask |= (1 << c.lane) | (1 << c.to_lane)
			if c.state != TrafficCar.LOOSE:
				if rear == null:
					rear = c
				front = c
			if mask == 15:
				break
		if mask == 15 and rear:
			rear.nudge = maxf(rear.nudge - 3.0, -13.0)
			if front != rear:
				front.nudge = minf(front.nudge + 2.0, 8.0)


func _recycle() -> void:
	var ps := player.road_s
	var front := ps
	var back := ps
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		var spent := c.state == TrafficCar.LOOSE and c.age > 6.0 and (c.s < ps - 25.0 or c.s > ps + 260.0)
		if spent or c.s < ps - BEHIND or c.s > ps + AHEAD + 160.0:
			c.retire()
			cars.remove_at(i)
			continue
		front = maxf(front, c.s)
		back = minf(back, c.s)
	if ps + AHEAD - front > next_gap:
		_row(maxf(front + next_gap, ps + 430.0))
	# Loitering? Then the traffic catches up from behind.
	if player.speed < 24.0 and rng.randf() < 0.06 and not player.wrecked:
		var lane := rng.randi() % 4
		if lane_free(lane, ps - 95.0, 30.0, 40.0, null):
			spawn(ps - 95.0, lane)


## Is there a stretch no car could weave through? Used by the tests.
func wall_ahead(from_s: float, to_s: float, span: float) -> bool:
	for c in cars:
		if c.s < from_s or c.s > to_s:
			continue
		var mask := 0
		for o in cars:
			if o.s >= c.s and o.s - c.s < span:
				mask |= 1 << Road.lane_of(o.u)
		if mask == 15:
			return true
	return false


func shift(offset: Vector3) -> void:
	for c in cars:
		c.global_position -= offset
