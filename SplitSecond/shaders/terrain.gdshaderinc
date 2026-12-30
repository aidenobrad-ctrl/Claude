// The lie of the land beside the canyon road: how high the ground is d metres out from the
// road's edge (negative on the far side), s metres along. Repeats every 20480 m.

float land_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float land_noise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	float y0 = mod(i.y, period);
	float y1 = mod(i.y + 1.0, period);
	return mix(mix(land_hash(vec2(i.x, y0)), land_hash(vec2(i.x + 1.0, y0)), f.x),
			mix(land_hash(vec2(i.x, y1)), land_hash(vec2(i.x + 1.0, y1)), f.x), f.y);
}

float land(float d, float s) {
	float a = abs(d);
	float side = d > 0.0 ? 0.0 : 40.0;
	float big = land_noise(vec2(a / 80.0 + side, s / 160.0), 128.0);
	float mid = land_noise(vec2(a / 32.0 + side + 7.0, s / 40.0), 512.0);
	float fine = land_noise(vec2(a / 9.0 + side + 19.0, s / 10.0), 2048.0);
	// Each side is by turns a rock face and a drop into the valley, mostly face on the left.
	float turn = land_noise(vec2(side + 3.5, s / 640.0), 32.0);
	float face = smoothstep(0.35, 0.60, turn + (d > 0.0 ? -0.08 : 0.16));
	float rise = smoothstep(1.0, 14.0, a) * (4.0 + 9.0 * mid) + smoothstep(8.0, 120.0, a) * (28.0 + 74.0 * big);
	float drop = -smoothstep(1.0, 46.0, a) * (18.0 + 20.0 * big) + smoothstep(70.0, 190.0, a) * (30.0 + 80.0 * big);
	float rough = (fine - 0.5) * smoothstep(2.0, 20.0, a) * (2.2 + 3.0 * face);
	return mix(drop, rise, face) + rough + (mid - 0.5) * 7.0 * smoothstep(6.0, 40.0, a) - 0.25;
}
