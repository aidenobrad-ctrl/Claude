class_name Places
## The places you can drive, and how each one bends, climbs and is lit. Any of them can be
## built with two, three or four lanes each way.

enum { CITY, BRIDGE, CANYON, TUNNEL }

## tight/open: sharpest and gentlest curve radius, m. twist: how fast a curve winds on, per
## 80 m stretch. hold: how many stretches a curve lasts. grade: steepest slope. lamp: height,
## spacing, brightness. wet: how much water lies on the road.
const ALL := [
	{
		"id": "city", "name": "MIDNIGHT LOOP", "note": "Downtown, sweeping curves",
		"tight": 1400.0, "open": 3600.0, "twist": 0.00032, "hold": [3, 7], "grade": 0.026, "climb": 0.011,
		"lamp": Vector3(9.5, 40.0, 1.0), "lamp_col": Color(1.0, 0.70, 0.40), "wet": 1.0,
		"fog": 0.0021, "fog_col": Color(0.085, 0.085, 0.145), "ambient": 0.9,
	},
	{
		"id": "bridge", "name": "SKYLINE BRIDGE", "note": "Long and fast, high over the bay",
		"tight": 2600.0, "open": 6000.0, "twist": 0.00016, "hold": [4, 9], "grade": 0.012, "climb": 0.005,
		"lamp": Vector3(9.5, 40.0, 0.95), "lamp_col": Color(0.74, 0.88, 1.0), "wet": 1.0,
		"fog": 0.0013, "fog_col": Color(0.050, 0.070, 0.125), "ambient": 1.0,
	},
	{
		"id": "canyon", "name": "CANYON PASS", "note": "Tight bends, steep climbs",
		"tight": 620.0, "open": 1700.0, "twist": 0.00085, "hold": [2, 4], "grade": 0.052, "climb": 0.021,
		"lamp": Vector3(9.5, 80.0, 1.25), "lamp_col": Color(1.0, 0.80, 0.56), "wet": 0.45,
		"fog": 0.0017, "fog_col": Color(0.040, 0.055, 0.095), "ambient": 1.0,
	},
	{
		"id": "tunnel", "name": "HARBOR TUNNEL", "note": "Bright, close walls, loud",
		"tight": 1100.0, "open": 3000.0, "twist": 0.00042, "hold": [3, 6], "grade": 0.030, "climb": 0.012,
		"lamp": Vector3(6.05, 10.0, 0.24), "lamp_col": Color(1.0, 0.83, 0.62), "wet": 0.25,
		"fog": 0.0026, "fog_col": Color(0.105, 0.088, 0.070), "ambient": 0.55,
	},
]
const LANES: Array[int] = [2, 3, 4]
## Fewer lanes, fewer ways through: each pass is worth more.
const LANE_PAY := {2: 2.0, 3: 1.5, 4: 1.0}


static func get_place(i: int) -> Dictionary:
	return ALL[clampi(i, 0, ALL.size() - 1)]


static func route_name(place: int, lanes: int) -> String:
	return "%s, %d LANES" % [get_place(place)["name"], lanes]
