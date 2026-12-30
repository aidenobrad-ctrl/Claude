shader_type spatial;
render_mode cull_back;

// The garage floor: polished black, a lit ring under the turntable, fading to nothing.
uniform vec3 ring : source_color = vec3(0.17, 0.55, 0.98);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	float r = length(p.xz);
	float n = texture(noise, p.xz * 0.35).a;
	float px = fwidth(r) + 0.004;
	float line = smoothstep(0.035 + px, 0.035, abs(r - 3.1));
	float inner = smoothstep(px, 0.0, abs(r - 2.85)) * 0.25;
	vec2 g = abs(fract(p.xz * 0.5) - 0.5);
	float seam = smoothstep(0.494 - fwidth(p.x) * 0.5, 0.5, max(g.x, g.y)) * step(3.1, r);
	float fade = smoothstep(15.0, 5.0, r);
	ALBEDO = vec3(0.006, 0.007, 0.009) * (0.8 + 0.4 * n) * fade;
	ROUGHNESS = mix(0.16, 0.30, n) + 0.25 * (1.0 - fade);
	SPECULAR = 0.16 * fade;
	EMISSION = ring * (line * 1.6 + inner + exp(-abs(r - 3.1) * 2.6) * 0.10) + vec3(0.03, 0.05, 0.08) * seam * fade;
}
