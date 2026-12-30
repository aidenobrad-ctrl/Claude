shader_type sky;

uniform int place = 0;        // as in places.gd: city, bridge, canyon, tunnel
uniform vec3 zenith : source_color = vec3(0.012, 0.018, 0.045);
uniform vec3 mid : source_color = vec3(0.045, 0.055, 0.12);
uniform vec3 glow_warm : source_color = vec3(0.42, 0.22, 0.24);
uniform vec3 glow_cool : source_color = vec3(0.10, 0.34, 0.62);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float skyline(float az, float cells, float lo, float hi, float seed) {
	float id = floor(az * cells);
	float r = hash(vec2(id, seed));
	float cluster = 0.35 + 0.65 * vnoise(vec2(az * 9.0, seed * 3.0));
	return mix(lo, hi, r * r) * cluster;
}

float ridge(float az, float seed) {
	return vnoise(vec2(az * 9.0, seed)) * 0.55 + vnoise(vec2(az * 23.0, seed + 5.0)) * 0.28 + vnoise(vec2(az * 61.0, seed + 9.0)) * 0.12 + vnoise(vec2(az * 170.0, seed + 11.0)) * 0.05;
}

vec3 moon_at(vec3 eye, vec3 dir, float size) {
	float m = dot(eye, normalize(dir));
	float disc = smoothstep(cos(size), cos(size * 0.94), m);
	float grey = 0.72 + 0.35 * vnoise(eye.xy * 55.0) - 0.15 * vnoise(eye.yx * 130.0);
	return vec3(0.92, 0.96, 1.0) * disc * grey * 1.5 + vec3(0.30, 0.42, 0.66) * (pow(max(m, 0.0), 60.0) * 0.20 + pow(max(m, 0.0), 900.0) * 0.35);
}

vec3 canyon_sky(vec3 eye, float az) {
	float y = eye.y;
	float up = max(y, 0.0);
	vec3 col = mix(vec3(0.030, 0.045, 0.090), vec3(0.006, 0.010, 0.026), smoothstep(0.0, 0.6, up));
	col += vec3(0.10, 0.15, 0.27) * exp(-up * 7.0) * 0.35;
	float band = exp(-pow(dot(eye, normalize(vec3(0.6, 0.35, 0.55))) * 3.2, 2.0));
	float dust = vnoise(eye.xz * 5.0 + eye.y * 3.0) * 0.6 + vnoise(eye.zy * 13.0) * 0.4;
	col += vec3(0.055, 0.065, 0.105) * band * (0.35 + dust) * smoothstep(0.05, 0.4, y);
	vec2 cell = eye.xz / (abs(y) + 0.45) * 170.0;
	float st = step(0.991 - 0.006 * band, hash(floor(cell))) * smoothstep(0.42, 0.10, length(fract(cell) - 0.5));
	col += vec3(0.75, 0.84, 1.0) * st * (0.25 + hash(floor(cell) + 3.0)) * smoothstep(0.04, 0.2, y);
	col += moon_at(eye, vec3(0.45, 0.62, -0.64), 0.030);
	float far_h = 0.03 + 0.17 * ridge(az, 2.0);
	float near_h = -0.02 + 0.15 * ridge(az + 0.37, 21.0);
	col = mix(col, vec3(0.034, 0.048, 0.088) + vec3(0.02, 0.03, 0.05) * smoothstep(0.0, far_h, y), smoothstep(0.0015, -0.0015, y - far_h));
	return mix(col, vec3(0.016, 0.022, 0.040), smoothstep(0.0015, -0.0015, y - near_h));
}

void sky() {
	float y = EYEDIR.y;
	float az = atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5;
	float up = max(y, 0.0);
	float warm = vnoise(vec2(az * 3.0, 2.0));
	float open = place == 1 ? 1.0 : 0.0;
	vec3 glow = mix(glow_cool, glow_warm, 0.12 + 0.45 * smoothstep(0.2, 0.9, warm));
	vec3 col = mix(mid, zenith, smoothstep(0.0, 0.55, up));
	col += glow * (0.55 * exp(-up * 9.0) + 0.16 * exp(-up * 3.0)) * mix(1.0, 0.55, open);
	// Low cloud catching the city's light.
	if (y > 0.02) {
		vec2 p = EYEDIR.xz / (y + 0.12);
		float cl = vnoise(p * 1.3) * 0.6 + vnoise(p * 3.1 + 4.0) * 0.3 + vnoise(p * 7.0) * 0.1;
		cl = smoothstep(0.42, 0.85, cl);
		col += glow * cl * 0.22 * exp(-up * 2.2);
		vec2 sp = floor(EYEDIR.xz / (y + 0.4) * 160.0);
		float st = step(0.9965 - 0.004 * open, hash(sp)) * smoothstep(0.18, 0.5, y) * (1.0 - cl);
		col += vec3(0.5, 0.56, 0.7) * st * hash(sp + 3.0);
	}
	if (place == 1) {
		col += moon_at(EYEDIR, vec3(0.45, 0.30, -0.84), 0.034);
	}
	// Two layers of far towers with lit windows. Over the bay they are a low shore, in places.
	float shore = mix(1.0, 0.42 * smoothstep(0.30, 0.62, vnoise(vec2(az * 7.0, 31.0))), open);
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		float cells = i == 0 ? 170.0 : 110.0;
		float h = skyline(az, cells, 0.012, i == 0 ? 0.13 : 0.085, 3.0 + fi * 5.0) * shore;
		if (y < h && y > -0.2) {
			vec3 body = mix(vec3(0.030, 0.040, 0.080), vec3(0.014, 0.018, 0.036), fi) + glow * 0.05 * (1.0 - fi);
			vec2 g = vec2(az * cells * 7.0, y * (i == 0 ? 420.0 : 330.0));
			float on = step(0.68, hash(floor(g) + fi * 17.0));
			vec2 f = fract(g);
			on *= step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.75);
			vec3 tint = mix(vec3(1.0, 0.68, 0.38), vec3(0.45, 0.75, 1.0), step(0.5, hash(floor(g) * 1.3)));
			col = body + tint * on * (0.35 + 0.35 * fi);
			float id = floor(az * cells);
			if (hash(vec2(id, 40.0 + fi)) > 0.86) {
				col += vec3(0.05, 0.55, 1.0) * smoothstep(h - 0.004, h - 0.002, y) * 1.2;
			}
		}
	}
	if (y < 0.0) {
		col = mix(col, vec3(0.018, 0.022, 0.038) + glow * 0.10, smoothstep(0.0, -0.10, y));
	}
	if (place == 2) {
		col = canyon_sky(EYEDIR, az);
	} else if (place == 3) {
		col = vec3(0.17, 0.14, 0.11) * (0.35 + 0.65 * smoothstep(-0.2, 0.9, y));
	}
	COLOR = col;
}
