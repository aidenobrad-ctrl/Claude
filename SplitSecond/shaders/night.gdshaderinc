// Shared night lighting. The streetlights stand at fixed spacing along the road, so their light
// and their reflections are computed in road coordinates (u = metres right of the centre line of
// our carriageway, s = metres along) instead of using hundreds of real lights.

global uniform vec3 road_o;     // a point on the centre line beside the player
global uniform vec3 road_f;     // the road's direction there (horizontal, unit)
global uniform vec4 road_par;   // x: s at road_o (mod 80), y: curvature, z: lamp brightness, w: game time
global uniform vec4 road_dim;   // x: half the width of our lanes, y: lamp height, z: lamp spacing (divides 80)
global uniform vec4 lamp_col;   // colour, and brightness in w

// The median wall stands 1.6 m left of our lanes.
#define HALF road_dim.x
#define LAMP_H road_dim.y
#define LAMP_GAP road_dim.z
#define MEDIAN (road_dim.x + 1.6)
#define LAMP_COL lamp_col.rgb

// Both carriageways share one lighting layout, mirrored about the median.
float carriage(float u) {
	return abs(u + MEDIAN) - MEDIAN;
}

float lamp_ds(float s, float phase) {
	float x = s - phase;
	return x - LAMP_GAP * round(x / LAMP_GAP);
}

vec2 world_to_road(vec3 w) {
	vec3 d = w - road_o;
	float a = dot(d.xz, road_f.xz);
	float l = dot(d.xz, vec2(-road_f.z, road_f.x));
	return vec2(l - 0.5 * road_par.y * a * a, a + road_par.x);
}

// Light arriving at a point from the nearest lamp of each row. n is in (right, up, forward).
float lamp_light(float c, float s, float y, vec3 n) {
	float e = 0.0;
	vec3 l = vec3(HALF - 0.6 - c, LAMP_H - y, -lamp_ds(s, 0.0));
	float d2 = dot(l, l);
	e += max(dot(n, l) * inversesqrt(d2) + 0.12, 0.0) / d2;
	l = vec3(1.6 - HALF - c, LAMP_H - y, -lamp_ds(s, LAMP_GAP * 0.5));
	d2 = dot(l, l);
	e += max(dot(n, l) * inversesqrt(d2) + 0.12, 0.0) / d2;
	return e * 90.0 * lamp_col.w;
}

// The lamps mirrored in a surface at (c, s, y) along direction r (right, up, forward).
float lamp_mirror(float c, float s, float y, vec3 r, float rough) {
	float t = (LAMP_H - y) / max(r.y, 0.012);
	float hc = c + r.x * t;
	float hs = s + r.z * t;
	float wc = 0.42 + rough * t * 0.55;
	float ws = 1.0 + rough * t * 2.4;
	float a = lamp_ds(hs, 0.0) / ws;
	float b = (hc - HALF + 0.6) / wc;
	float e = exp(-a * a - b * b);
	a = lamp_ds(hs, LAMP_GAP * 0.5) / ws;
	b = (hc + HALF - 1.6) / wc;
	e += exp(-a * a - b * b);
	return e * step(0.0, r.y) * min(1.0, 2.2 / (wc * ws) + 0.06) * min(lamp_col.w * 1.6, 1.0);
}
