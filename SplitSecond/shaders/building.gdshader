shader_type spatial;
render_mode unshaded, shadows_disabled;

// INSTANCE_CUSTOM: seed, then the building's size in metres (width, height, depth).
varying vec3 local;
varying vec3 nrm;
varying flat vec4 info;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	info = INSTANCE_CUSTOM;
	local = (VERTEX + vec3(0.0, 0.5, 0.0)) * info.yzw;
	nrm = NORMAL;
}

void fragment() {
	float seed = info.x;
	vec3 col = mix(vec3(0.006, 0.008, 0.015), vec3(0.012, 0.013, 0.020), fract(seed * 41.7));
	float h = local.y / info.z;
	col += vec3(0.035, 0.022, 0.018) * exp(-local.y * 0.045);      // street glow at the foot
	if (abs(nrm.y) < 0.5) {
		float along = abs(nrm.x) > 0.5 ? local.z : local.x;
		vec2 cell = vec2(along / mix(1.5, 2.6, fract(seed * 7.7)), local.y / mix(3.2, 3.9, fract(seed * 3.1)));
		vec2 id = floor(cell);
		vec2 f = fract(cell);
		vec2 w = fwidth(cell);
		float r = hash2(id + seed * 91.0);
		float floor_r = hash2(vec2(id.y, seed * 57.0));
		// Rooms span two or three windows, and a few whole floors stay lit.
		float room = hash2(vec2(floor(id.x / (2.0 + floor(fract(seed * 11.3) * 2.0))), id.y) + seed * 91.0);
		float lit = step(1.0 - mix(0.08, 0.26, fract(seed * 13.7)), room) * step(0.12, r) + step(0.94, floor_r) * step(0.2, r);
		vec2 m = smoothstep(vec2(0.14, 0.2), vec2(0.14, 0.2) + max(w, 0.02), f) * (1.0 - smoothstep(vec2(0.86, 0.78) - max(w, 0.02), vec2(0.86, 0.78), f));
		float win = m.x * m.y * min(lit, 1.0);
		float detail = 1.0 - smoothstep(0.35, 0.9, max(w.x, w.y));
		win = mix(0.09, win, detail);
		vec3 tint = mix(vec3(1.0, 0.66, 0.34), vec3(0.42, 0.70, 1.0), step(0.55, fract(seed * 5.3 + floor(room * 40.0) * 0.21)));
		col += tint * win * (0.25 + 0.75 * room * hash2(id * 1.7 + seed)) * mix(1.0, 0.72, f.y) * 0.46;
		col += vec3(0.004, 0.006, 0.010) * m.x * m.y * detail;     // unlit glass
		// Some towers wear a lit crown or a vertical neon fin.
		float sel = fract(seed * 23.17);
		vec3 neon = sel < 0.5 ? vec3(0.10, 0.62, 1.0) : (sel < 0.8 ? vec3(0.0, 0.9, 1.0) : vec3(0.85, 0.22, 0.95));
		if (fract(seed * 17.9) > 0.70) {
			float edge = (info.z - local.y);
			float e = fwidth(edge);
			col += neon * (smoothstep(0.42 + e, 0.42, edge) * 1.5 + exp(-edge * 0.30) * 0.10);
		}
		if (fract(seed * 29.3) > 0.86) {
			float half_w = (abs(nrm.x) > 0.5 ? info.w : info.y) * 0.5;
			float fin = abs(abs(along) - half_w * 0.86);
			float e = fwidth(fin);
			col += neon * (smoothstep(0.16 + e, 0.16, fin) * 1.2 + exp(-fin * 0.9) * 0.05) * step(0.12, h);
		}
	}
	ALBEDO = col;
}
