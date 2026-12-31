class_name Catalog
## The six player cars, their upgrades and prices, and the paint shop.

const MAX_LEVEL := 5
const PARTS: Array[String] = ["engine", "turbo", "tires", "brakes", "aero"]
const PART_NAMES := {"engine": "ENGINE", "turbo": "TURBO", "tires": "TIRES", "brakes": "BRAKES", "aero": "AERO"}
const PART_NOTES := {
	"engine": "More torque, higher redline",
	"turbo": "More boost, faster spool",
	"tires": "More grip in every direction",
	"brakes": "Shorter stopping distance",
	"aero": "More downforce, less drag",
}

## torque: peak engine torque off boost (Nm). boost: extra torque at full boost (0.5 = +50%).
## psi: gauge reading at full boost. spool: seconds to full boost. v1/v6: speed at the redline in
## first and sixth (m/s). mu: tire grip. cda/cla: drag and downforce area (m2). awd: front share.
const CARS := {
	"hoshida-raiko": {
		"tag": "RWD  STREET COUPE", "price": 0, "mass": 1240.0, "awd": 0.0, "front_weight": 0.52,
		"torque": 232.0, "boost": 0.42, "psi": 9.0, "spool": 0.55, "redline": 7600.0, "peak": 0.62, "v1": 19.5, "v6": 79.0,
		"mu": 1.32, "cda": 0.63, "cla": 0.45, "brake": 0.98, "cg": 0.46, "voice": 4,
	},
	"hoshida-kiri-rs": {
		"tag": "AWD  RALLY SEDAN", "price": 18000, "mass": 1460.0, "awd": 0.42, "front_weight": 0.56,
		"torque": 285.0, "boost": 0.62, "psi": 17.0, "spool": 0.62, "redline": 7400.0, "peak": 0.55, "v1": 19.0, "v6": 82.0,
		"mu": 1.36, "cda": 0.70, "cla": 0.75, "brake": 1.02, "cg": 0.50, "voice": 4,
	},
	"stallworth-ironside-454": {
		"tag": "RWD  BIG-BLOCK MUSCLE", "price": 42000, "mass": 1680.0, "awd": 0.0, "front_weight": 0.54,
		"torque": 640.0, "boost": 0.20, "psi": 6.0, "spool": 0.25, "redline": 6400.0, "peak": 0.50, "v1": 24.0, "v6": 86.0,
		"mu": 1.31, "cda": 0.72, "cla": 0.50, "brake": 1.00, "cg": 0.50, "voice": 8,
	},
	"halden-aster-gt": {
		"tag": "RWD  TWIN-TURBO GT", "price": 95000, "mass": 1430.0, "awd": 0.0, "front_weight": 0.47,
		"torque": 430.0, "boost": 0.52, "psi": 15.0, "spool": 0.42, "redline": 7800.0, "peak": 0.60, "v1": 23.0, "v6": 92.0,
		"mu": 1.42, "cda": 0.62, "cla": 1.05, "brake": 1.12, "cg": 0.45, "voice": 6,
	},
	"orsini-saetta": {
		"tag": "RWD  MID-ENGINE SUPERCAR", "price": 220000, "mass": 1420.0, "awd": 0.0, "front_weight": 0.43,
		"torque": 560.0, "boost": 0.55, "psi": 18.0, "spool": 0.36, "redline": 8600.0, "peak": 0.66, "v1": 26.0, "v6": 101.0,
		"mu": 1.50, "cda": 0.60, "cla": 1.60, "brake": 1.20, "cg": 0.41, "voice": 10,
	},
	"arcline-vanta": {
		"tag": "AWD  HYPERCAR", "price": 520000, "mass": 1690.0, "awd": 0.38, "front_weight": 0.45,
		"torque": 820.0, "boost": 0.70, "psi": 26.0, "spool": 0.30, "redline": 8400.0, "peak": 0.62, "v1": 29.0, "v6": 118.0,
		"mu": 1.57, "cda": 0.61, "cla": 1.90, "brake": 1.28, "cg": 0.40, "voice": 12,
	},
}

const ORDER: Array[String] = ["hoshida-raiko", "hoshida-kiri-rs", "stallworth-ironside-454", "halden-aster-gt", "orsini-saetta", "arcline-vanta"]

const PAINTS: Array[Color] = [
	Color("e8ecf0"), Color("0c0d10"), Color("4a4f57"), Color("2b8dfb"), Color("123a8c"), Color("18c4d8"),
	Color("c7262e"), Color("f07a10"), Color("e8b520"), Color("6a2bd9"), Color("d42a8a"), Color("8a6a4a"),
]
const GLOWS: Array[Color] = [
	Color("000000"), Color("2b8dfb"), Color("19e6ff"), Color("ffffff"), Color("ff2f3d"), Color("ff7a18"), Color("ffc21c"), Color("9b3bff"), Color("ff3bd0"),
]
const PAINT_PRICE := 500
const GLOW_PRICE := 750


static func display_name(id: String) -> String:
	return CarMeta.CARS[id]["name"]


## What the next level of a part costs, or -1 when it is maxed out.
static func upgrade_price(id: String, level: int) -> int:
	if level >= MAX_LEVEL:
		return -1
	var base := 900.0 + float(CARS[id]["price"]) * 0.045
	return int(round(base * pow(1.65, level) / 50.0) * 50.0)


## Everything still to buy: the cars that are missing, and every upgrade up to the top level.
static func cost_to_max(owned: Dictionary) -> int:
	var sum := 0
	for id in ORDER:
		var levels: Dictionary = owned[id]["levels"] if owned.has(id) else {}
		if not owned.has(id):
			sum += int(CARS[id]["price"])
		for part in PARTS:
			for level in range(int(levels.get(part, 0)), MAX_LEVEL):
				sum += upgrade_price(id, level)
	return sum


## The car's physics numbers with its upgrades fitted.
static func tuned(id: String, levels: Dictionary) -> Dictionary:
	var s: Dictionary = CARS[id].duplicate()
	var e := float(levels.get("engine", 0))
	var t := float(levels.get("turbo", 0))
	var g := float(levels.get("tires", 0))
	var b := float(levels.get("brakes", 0))
	var a := float(levels.get("aero", 0))
	s["torque"] *= 1.0 + 0.055 * e
	s["redline"] += 80.0 * e
	s["boost"] *= 1.0 + 0.11 * t
	s["boost"] += 0.03 * t
	s["psi"] += 1.6 * t
	s["spool"] *= 1.0 - 0.09 * t
	s["mu"] += 0.034 * g
	s["brake"] += 0.055 * b
	s["cda"] *= 1.0 - 0.018 * a
	s["cla"] += 0.20 * a
	# Taller gearing keeps pace with the extra power.
	s["v6"] *= 1.0 + 0.012 * (e + t)
	return s


## Bars for the garage, 0..1.
static func ratings(id: String, levels: Dictionary) -> Dictionary:
	var s := tuned(id, levels)
	var peak_t: float = s["torque"] * (1.0 + s["boost"])
	var kw := peak_t * float(s["redline"]) * TAU / 60.0 * 0.80 / 1000.0
	var top := minf(pow(kw * 1000.0 * 0.88 / (0.5 * 1.2 * float(s["cda"])), 1.0 / 3.0) * 0.965, float(s["v6"]) * 1.02)
	return {
		"power": kw, "top": top,
		"SPEED": clampf((top - 55.0) / 65.0, 0.05, 1.0),
		"ACCEL": clampf((kw * 1000.0 / float(s["mass"]) - 60.0) / 700.0, 0.05, 1.0),
		"GRIP": clampf((float(s["mu"]) + float(s["cla"]) * 0.05 - 1.22) / 0.72, 0.05, 1.0),
		"BRAKING": clampf((float(s["brake"]) - 0.85) / 0.75, 0.05, 1.0),
	}
