shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float focus = 0.0;        // bullet time
uniform float speed = 0.0;        // 0..1
uniform float danger = 0.0;       // crash flash
uniform float gain = 0.0;         // near-miss pulse
uniform float clock = 0.0;        // unscaled seconds
uniform float aspect = 1.78;

float hash(float x) {
	return fract(sin(x * 91.3458) * 47453.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float r = length(p) / (0.5 * sqrt(aspect * aspect + 1.0));
	float edge = smoothstep(0.42, 1.05, r);
	vec3 cyan = vec3(0.05, 0.72, 1.0);
	vec3 col = vec3(0.0);
	float a = 0.0;
	// Bullet time: cyan vignette with a slow ripple.
	float ripple = 0.75 + 0.25 * sin(r * 26.0 - clock * 5.0);
	col += cyan * focus * (edge * edge * 0.75 * ripple + 0.035);
	a += focus * edge * 0.55;
	// Speed: thin radial streaks at the rim.
	float ang = atan(p.y, p.x) * 28.0;
	float id = floor(ang);
	float f = fract(ang) - 0.5;
	float run = fract(hash(id) + clock * (0.9 + hash(id + 7.0)) * 1.6);
	float streak = smoothstep(0.5, 0.0, abs(f) * 6.0) * step(0.72, hash(id + floor(clock * 3.0 + hash(id)) * 13.0));
	streak *= smoothstep(0.62, 0.95, r) * smoothstep(0.25, 0.0, abs(r - mix(0.6, 1.2, run)));
	col += mix(vec3(0.75, 0.85, 1.0), cyan, 0.35 + focus * 0.6) * streak * (speed * 0.28 + focus * 0.25);
	a += speed * 0.28 * smoothstep(0.55, 1.1, r);
	col += cyan * gain * edge * 0.35;
	col += vec3(1.0, 0.10, 0.06) * danger * (edge * edge * 0.55 + 0.05);
	a += danger * edge * edge * 0.45;
	COLOR = vec4(col, clamp(a, 0.0, 0.9));
}
