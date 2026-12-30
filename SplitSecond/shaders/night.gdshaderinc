// Shared night lighting. The streetlights stand at fixed spacing along the road, so their light
// and their reflections are computed in road coordinates (u = metres right of the centre line of
// our carriageway, s = metres along) instead of using hundreds of real lights.

global uniform vec3 road_o;     // a point on the centre line beside the player
global uniform vec3 road_f;     // the road's direction there (horizontal, unit)
global uniform vec4 road_par;   // x: s at road_o (mod 40), y: curvature, z: lamp brightness, w: game time

const float LAMP_H = 9.5;
const float LAMP_GAP = 40.0;
const float MEDIAN = 9.6;       // the median wall stands at u = -9.6
const vec3 LAMP_COL = vec3(1.0, 0.70, 0.40);
const float FOG_K = 0.0021;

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
	vec3 l = vec3(7.4 - c, LAMP_H - y, -lamp_ds(s, 0.0));
	float d2 = dot(l, l);
	e += max(dot(n, l) * inversesqrt(d2) + 0.12, 0.0) / d2;
	l = vec3(-6.4 - c, LAMP_H - y, -lamp_ds(s, 20.0));
	d2 = dot(l, l);
	e += max(dot(n, l) * inversesqrt(d2) + 0.12, 0.0) / d2;
	return e * 90.0;
}

// The lamps mirrored in a surface at (c, s, y) along direction r (right, up, forward).
float lamp_mirror(float c, float s, float y, vec3 r, float rough) {
	float t = (LAMP_H - y) / max(r.y, 0.012);
	float hc = c + r.x * t;
	float hs = s + r.z * t;
	float wc = 0.42 + rough * t * 0.55;
	float ws = 1.0 + rough * t * 2.4;
	float a = lamp_ds(hs, 0.0) / ws;
	float b = (hc - 7.4) / wc;
	float e = exp(-a * a - b * b);
	a = lamp_ds(hs, 20.0) / ws;
	b = (hc + 6.4) / wc;
	e += exp(-a * a - b * b);
	return e * step(0.0, r.y) * min(1.0, 2.2 / (wc * ws) + 0.06);
}
