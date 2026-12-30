extends Node
## A driver for tests and screenshots. Several times a second it imagines moving to each lane,
## at full speed or on the brakes, plays the traffic forward a few seconds, and takes the plan
## that stays clear the longest. It drives through the same inputs a thumb would give.

var target := 1
var top := 60.0                   # m/s it is happy with
var margin := 0.45                # air it wants beside other cars; less is bolder
var braking := false
var wait := 0.0
var last_words := ""
var clumsy := 0.0                 # seconds between lapses, when it yanks the wheel; 0 = never
var clock := 0.0
var yank := 1.0

const STEP := 0.12
const LOOK := 26


func drive(run: Run, dt: float) -> void:
	var car := run.car
	var lat := car.linear_velocity.dot(Vector3(cos(car.road_heading), 0, sin(car.road_heading)))
	wait -= dt
	if wait <= 0.0:
		wait = 0.1
		_plan(run, lat)
	var err := Road.lane_u(target) - car.road_u
	car.in_steer = clampf(err * 0.55 - lat * 0.24, -1.0, 1.0)
	car.in_brake = 1.0 if braking else 0.0
	car.in_gas = 0.0 if braking or car.speed > top else 1.0
	car.in_hand = false
	clock += dt
	if clumsy > 0.0 and fposmod(clock, clumsy) < 1.2:
		car.in_steer = yank
		car.in_brake = 0.0
		car.in_gas = 1.0
		car.in_hand = fposmod(clock, clumsy * 2.0) < 0.7
	elif clumsy > 0.0:
		yank = 1.0 if int(clock / clumsy) % 3 != 1 else -1.0
	var near := ""
	for c in run.traffic.cars:
		if absf(c.s - car.road_s) < 9.0:
			near += "  [%s ds %.1f u %.1f v %.0f state %d]" % [c.kind, c.s - car.road_s, c.u, c.v, c.state]
	last_words = "u %.1f to lane %d v %.0f lat %.1f%s" % [car.road_u, target, car.speed, lat, near]


func _plan(run: Run, lat: float) -> void:
	var car := run.car
	var best := -1000.0
	var hw := float(car.meta["width"]) * 0.5
	var hl := float(car.meta["length"]) * 0.5
	var pick := target
	var brake := false
	for lane in Road.lanes:
		for slow: bool in [false, true]:
			var clear := _clear(run, lane, slow, lat, hw, hl)
			var score := clear * 10.0
			score -= absf(Road.lane_u(lane) - car.road_u) * 0.25
			score -= 4.0 if slow else 0.0
			score += 1.5 if lane == target else 0.0
			if score > best:
				best = score
				pick = lane
				brake = slow
	target = pick
	braking = brake and car.speed > 12.0


## Seconds this plan stays clear of everything.
func _clear(run: Run, lane: int, slow: bool, lat: float, hw: float, hl: float) -> float:
	var car := run.car
	var u := car.road_u
	var goal := Road.lane_u(lane)
	var s := car.road_s
	var v := car.speed
	var w := lat
	var cars: Array[TrafficCar] = []
	for c in run.traffic.cars:
		if c.s - s > -14.0 and c.s - s < 200.0:
			cars.append(c)
	for i in LOOK:
		var t := i * STEP
		for c in cars:
			if absf(c.s + c.v * t - s) < c.half_l + hl + 0.8 and absf(c.u - u) < c.half_w + hw + margin:
				return t
		var a := clampf(((goal - u) * 0.55 - w * 0.24), -1.0, 1.0) * 16.0
		w += a * STEP
		u += w * STEP
		v = maxf(v - 9.0 * STEP, 8.0) if slow else minf(v + 1.5 * STEP, top)
		s += v * STEP
	return LOOK * STEP
