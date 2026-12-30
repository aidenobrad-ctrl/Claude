shader_type sky;

// Softboxes in a dark room, for the garage's reflections.
float panel(vec2 p, vec2 centre, vec2 size, float soft) {
	vec2 d = abs(p - centre) - size;
	return smoothstep(soft, -soft, max(d.x, d.y));
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col = mix(vec3(0.012, 0.014, 0.020), vec3(0.035, 0.040, 0.055), smoothstep(-0.2, 0.9, d.y));
	if (d.y > 0.05) {
		vec2 c = d.xz / d.y;
		col += vec3(1.0, 0.98, 0.95) * 4.2 * panel(c, vec2(0.0, 0.0), vec2(0.15, 2.1), 0.03);
		col += vec3(0.85, 0.93, 1.0) * 2.6 * panel(c, vec2(1.45, 0.0), vec2(0.07, 2.4), 0.03);
		col += vec3(0.85, 0.93, 1.0) * 2.6 * panel(c, vec2(-1.45, 0.0), vec2(0.07, 2.4), 0.03);
	}
	float az = atan(d.x, -d.z);
	col += vec3(0.10, 0.48, 1.0) * 1.3 * panel(vec2(az, d.y), vec2(1.57, 0.16), vec2(1.0, 0.035), 0.02);
	col += vec3(0.10, 0.48, 1.0) * 1.3 * panel(vec2(az, d.y), vec2(-1.57, 0.16), vec2(1.0, 0.035), 0.02);
	col += vec3(0.05, 0.75, 1.0) * 0.5 * panel(vec2(abs(az), d.y), vec2(3.1, 0.25), vec2(0.5, 0.09), 0.03);
	COLOR = col;
}
